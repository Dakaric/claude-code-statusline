#!/usr/bin/env bash
# Robustheit der Account-Snapshots gegen Dateien, die nicht so aussehen wie erwartet.
#
# first_seen: Die Labels A, B, C folgen first_seen. Scheitert das Lesen eines
# vorhandenen Snapshots, etwa weil ein ueberlasteter Rechner den Lauf mittendrin
# abbricht, darf der Lauf den Snapshot nicht mit first_seen = jetzt neu anlegen: sonst
# tauschen A und B die Plaetze.
#
# Streudateien: Eine leere oder kaputte *.json im Ordner darf das Schreiben der echten
# Snapshots nicht blockieren, sonst friert der Stand jedes Accounts dauerhaft ein.
set -u

root=$(cd "$(dirname "$0")/.." && pwd)
test_now=1788870000
acct_a="aaaaaaaa-0000-0000-0000-000000000001"
acct_b="bbbbbbbb-0000-0000-0000-000000000002"
failed=0

run_statusline() {
  local sandbox=$1 fixture=$2
  HOME="$sandbox" NO_COLOR=1 STATUSLINE_NOW="$test_now" \
    env -u ENABLE_PROMPT_CACHING_1H -u CLAUDE_CONFIG_DIR bash "$root/statusline.sh" \
    < "$root/tests/fixtures/$fixture.json" >/dev/null
}

check_first_seen_survives_unreadable_snapshot() {
  local sandbox snapshot seen_before seen_after
  sandbox=$(mktemp -d)
  snapshot="$sandbox/.claude/statusline-accounts/$acct_a.json"
  HOME="$sandbox" STATUSLINE_NOW="$test_now" \
    bash "$root/tests/setup/vergifteter-snapshot.sh" "$sandbox" >/dev/null
  seen_before=$(jq -r '.first_seen' "$snapshot")

  chmod 000 "$snapshot"
  run_statusline "$sandbox" vergifteter-snapshot
  chmod 644 "$snapshot"

  seen_after=$(jq -r '.first_seen' "$snapshot")
  rm -rf "$sandbox"
  if [ "$seen_after" != "$seen_before" ]; then
    printf 'FEHLER snapshots: first_seen %s wurde zu %s\n' "$seen_before" "$seen_after"
    return 1
  fi
  printf 'ok     snapshots (unlesbarer Snapshot bleibt unangetastet)\n'
}

check_stray_files_do_not_block_writes() {
  local sandbox accounts
  sandbox=$(mktemp -d)
  accounts="$sandbox/.claude/statusline-accounts"
  HOME="$sandbox" STATUSLINE_NOW="$test_now" \
    bash "$root/tests/setup/zwei-accounts.sh" "$sandbox" >/dev/null
  : > "$accounts/leer.json"
  echo 'kein json' > "$accounts/kaputt.json"

  run_statusline "$sandbox" zwei-accounts

  if [ ! -f "$accounts/$acct_a.json" ] || [ ! -f "$accounts/$acct_a.history" ]; then
    printf 'FEHLER snapshots: Streudateien blockieren Snapshot und Historie\n'
    rm -rf "$sandbox"
    return 1
  fi
  rm -rf "$sandbox"
  printf 'ok     snapshots (Streudateien blockieren nichts)\n'
}

# Die Mail kommt aus ~/.claude.json und gehoert dem Login: nach einem Lauf traegt der
# Snapshot von A die Mail aus claude.json. Bs Snapshot gehoert nicht zu diesem Lauf, den
# Fall deckt der naechste Check ab.
check_mail_follows_login() {
  local sandbox accounts mail_a
  sandbox=$(mktemp -d)
  accounts="$sandbox/.claude/statusline-accounts"
  HOME="$sandbox" STATUSLINE_NOW="$test_now" \
    bash "$root/tests/setup/link-handler-ziel.sh" "$sandbox" >/dev/null
  run_statusline "$sandbox" zwei-accounts
  mail_a=$(jq -r '.email // ""' "$accounts/$acct_a.json")
  rm -rf "$sandbox"
  if [ "$mail_a" != a@example.com ]; then
    printf 'FEHLER snapshots: Mail von A ist %s, erwartet a@example.com\n' "$mail_a"
    return 1
  fi
  printf 'ok     snapshots (Mail landet beim Login)\n'
}

# Eingeloggt ist A, der Payload gehoert noch B (wie fremder-payload). Bs Snapshot wird
# in diesem Lauf geschrieben. Er darf nicht As Mail bekommen und muss seine eigene
# behalten: sonst wechselte der Klick auf "-> B" zu A, oder er fiele nach jedem
# Kontowechsel still auf die Rotation zurueck.
# Die Variable heisst bewusst nicht sandbox: lib.sh nutzt "local sandbox", im
# Subshell-Source meldet shellcheck sonst SC2031.
check_mail_not_given_to_foreign_owner() {
  local home accounts mail_b captured_b
  home=$(mktemp -d)
  accounts="$home/.claude/statusline-accounts"
  (
    # shellcheck source=tests/setup/lib.sh
    . "$root/tests/setup/lib.sh"
    setup_accounts "$home" "$test_now" 5 501120 1 7200 a@example.com b@example.com
    write_snapshot "$home" "$ACCT_A" "$((test_now - 100))" "$((test_now - 600))" \
      43 "$((test_now + 293760))" 10 "$((test_now + 3600))" a@example.com
  )
  run_statusline "$home" fremder-payload
  mail_b=$(jq -r '.email // ""' "$accounts/$acct_b.json")
  captured_b=$(jq -r '.captured_at' "$accounts/$acct_b.json")
  rm -rf "$home"
  if [ "$captured_b" != "$test_now" ]; then
    printf 'FEHLER snapshots: Bs Snapshot wurde nicht geschrieben, der Fall prueft nichts\n'
    return 1
  fi
  if [ "$mail_b" != b@example.com ]; then
    printf 'FEHLER snapshots: B hat die Mail %s, erwartet seine eigene b@example.com\n' "$mail_b"
    return 1
  fi
  printf 'ok     snapshots (fremder Besitzer behaelt seine Mail)\n'
}

# Farbe im wk-Segment: der eigene Wert behaelt die Farbe des Wochenstands, jeder fremde
# Account ist abgeblendet wie im 5h-Segment. Die Marker, mit denen jq die fremden Eintraege
# auszeichnet, duerfen nie in der Ausgabe landen. Dieser Lauf ist der einzige ohne NO_COLOR.
check_wk_dims_foreign_accounts() {
  local sandbox output dim=$'\033[2;37m' own_color=$'\033[92m'
  sandbox=$(mktemp -d)
  HOME="$sandbox" STATUSLINE_NOW="$test_now" \
    bash "$root/tests/setup/zwei-accounts.sh" "$sandbox" >/dev/null
  output=$(HOME="$sandbox" STATUSLINE_NOW="$test_now" \
    env -u NO_COLOR -u ENABLE_PROMPT_CACHING_1H -u CLAUDE_CONFIG_DIR bash "$root/statusline.sh" \
    < "$root/tests/fixtures/zwei-accounts.json")
  rm -rf "$sandbox"
  if [[ "$output" != *"${own_color}wk A 24% (5.2d) "* ]]; then
    printf 'FEHLER snapshots: eigener wk-Wert hat nicht die Wochenfarbe\n'
    return 1
  fi
  if [[ "$output" != *"${dim}B 78% (0.9d)"* ]]; then
    printf 'FEHLER snapshots: fremder wk-Wert ist nicht abgeblendet\n'
    return 1
  fi
  if [[ "$output" == *$'\001'* || "$output" == *$'\002'* ]]; then
    printf 'FEHLER snapshots: Marker-Zeichen in der Ausgabe\n'
    return 1
  fi
  printf 'ok     snapshots (fremde Accounts im wk-Segment abgeblendet)\n'
}

# Legt die Konstellation der Konfigordner-Checks an: ~/.claude.json nennt A, der eigene
# Ordner konto-b nennt B. As Snapshot traegt denselben Wochen-Reset wie der Payload
# zwei-accounts, ueber den Reset ginge der Stand also an A. Das zweite Argument ist der
# Offset von Bs Wochen-Reset zu jetzt: negativ heisst, Bs Fenster ist abgelaufen.
setup_config_dir_case() {
  local home=$1 wk_off_b=$2
  (
    # shellcheck source=tests/setup/lib.sh
    . "$root/tests/setup/lib.sh"
    setup_accounts "$home" "$test_now" 78 "$wk_off_b" 40 -3600
    write_snapshot "$home" "$ACCT_A" "$((test_now - 100))" "$((test_now - 600))" \
      20 1789318800 10 "$((test_now + 3600))"
    mkdir -p "$home/konto-b"
    printf '{ "oauthAccount": { "accountUuid": "%s" } }\n' "$ACCT_B" > "$home/konto-b/.claude.json"
  )
}

run_as_config_dir_b() {
  HOME="$1" NO_COLOR=1 STATUSLINE_NOW="$test_now" CLAUDE_CONFIG_DIR="$1/konto-b" \
    env -u ENABLE_PROMPT_CACHING_1H bash "$root/statusline.sh" \
    < "$root/tests/fixtures/zwei-accounts.json" >/dev/null
}

# Bs Fenster ist abgelaufen: Mit eigenem Ordner gehoert der Stand B, obwohl der Reset zu A
# passt. A bleibt unangetastet, und der Jarvis-Snapshot entsteht nicht, den schreibt nur
# das Systemkonto.
check_config_dir_owns_reading() {
  local home accounts captured_a captured_b
  home=$(mktemp -d)
  accounts="$home/.claude/statusline-accounts"
  setup_config_dir_case "$home" -3600
  run_as_config_dir_b "$home"
  captured_a=$(jq -r '.captured_at' "$accounts/$acct_a.json")
  captured_b=$(jq -r '.captured_at' "$accounts/$acct_b.json")
  if [ -e "$home/.claude/jarvis-rate-limits.json" ]; then
    rm -rf "$home"
    printf 'FEHLER snapshots: Worker-Konto schreibt den Jarvis-Snapshot\n'
    return 1
  fi
  rm -rf "$home"
  if [ "$captured_b" != "$test_now" ] || [ "$captured_a" = "$test_now" ]; then
    printf 'FEHLER snapshots: Stand ging an A (%s) statt an B (%s)\n' "$captured_a" "$captured_b"
    return 1
  fi
  printf 'ok     snapshots (eigener Konfigordner bestimmt das Konto)\n'
}

# Bs Fenster laeuft noch mit einem anderen Reset: Der Stand stammt aus einer Session von
# vor einem /login im Ordner. Er geht ueber den Wochen-Reset an A, nicht an B.
check_config_dir_keeps_reset_matching() {
  local home accounts captured_a captured_b
  home=$(mktemp -d)
  accounts="$home/.claude/statusline-accounts"
  setup_config_dir_case "$home" 77760
  run_as_config_dir_b "$home"
  captured_a=$(jq -r '.captured_at' "$accounts/$acct_a.json")
  captured_b=$(jq -r '.captured_at' "$accounts/$acct_b.json")
  rm -rf "$home"
  if [ "$captured_a" != "$test_now" ] || [ "$captured_b" = "$test_now" ]; then
    printf 'FEHLER snapshots: alter Stand ging an B (%s) statt an A (%s)\n' "$captured_b" "$captured_a"
    return 1
  fi
  printf 'ok     snapshots (laufendes Fenster im Konfigordner zaehlt den Reset)\n'
}

# Frisch eingeloggtes Konto C ohne Snapshot im Ordner konto-c. Der Payload hat 5h-Reset
# 1788882000. Passt As Snapshot nur im Wochen-Reset, gehoert der Stand C. Passt er auch im
# 5h-Reset, stammt der Stand aus einer Session von vor dem /login und geht an A.
# Argument: 5h-Reset in As Snapshot. Ausgabe: Besitzer des Stands, A oder C.
owner_for_fresh_login() {
  local home accounts acct_c="cccccccc-0000-0000-0000-000000000003" owner
  home=$(mktemp -d)
  accounts="$home/.claude/statusline-accounts"
  (
    # shellcheck source=tests/setup/lib.sh
    . "$root/tests/setup/lib.sh"
    setup_accounts "$home" "$test_now" 78 77760 40 -3600
    write_snapshot "$home" "$ACCT_A" "$((test_now - 100))" "$((test_now - 600))" \
      20 1789318800 10 "$1"
  )
  mkdir -p "$home/konto-c"
  printf '{ "oauthAccount": { "accountUuid": "%s" } }\n' "$acct_c" > "$home/konto-c/.claude.json"
  HOME="$home" NO_COLOR=1 STATUSLINE_NOW="$test_now" CLAUDE_CONFIG_DIR="$home/konto-c" \
    env -u ENABLE_PROMPT_CACHING_1H bash "$root/statusline.sh" \
    < "$root/tests/fixtures/zwei-accounts.json" >/dev/null
  owner=-
  [ "$(jq -r '.captured_at' "$accounts/$acct_a.json")" = "$test_now" ] && owner=A
  [ -e "$accounts/$acct_c.json" ] && owner="${owner#-}C"
  rm -rf "$home"
  printf '%s' "$owner"
}

check_fresh_login_in_config_dir() {
  local own stale
  own=$(owner_for_fresh_login "$((test_now + 3600))")
  stale=$(owner_for_fresh_login 1788882000)
  if [ "$own" != C ] || [ "$stale" != A ]; then
    printf 'FEHLER snapshots: frischer Login, eigener Stand an %s (erwartet C), alter an %s (erwartet A)\n' \
      "$own" "$stale"
    return 1
  fi
  printf 'ok     snapshots (frischer Login im Konfigordner, alter Stand bleibt beim alten Konto)\n'
}

# Gegenprobe ohne CLAUDE_CONFIG_DIR: dieselbe Konstellation ordnet den Stand ueber den
# Wochen-Reset A zu, wie vor der Konto-Erkennung, und der Jarvis-Snapshot entsteht.
check_without_config_dir_uses_home() {
  local home accounts captured_a
  home=$(mktemp -d)
  accounts="$home/.claude/statusline-accounts"
  (
    # shellcheck source=tests/setup/lib.sh
    . "$root/tests/setup/lib.sh"
    setup_accounts "$home" "$test_now" 78 77760 40 -3600
    write_snapshot "$home" "$ACCT_A" "$((test_now - 100))" "$((test_now - 600))" \
      20 1789318800 10 "$((test_now + 3600))"
  )
  run_statusline "$home" zwei-accounts
  captured_a=$(jq -r '.captured_at' "$accounts/$acct_a.json")
  if [ ! -e "$home/.claude/jarvis-rate-limits.json" ]; then
    rm -rf "$home"
    printf 'FEHLER snapshots: Systemkonto schreibt keinen Jarvis-Snapshot\n'
    return 1
  fi
  rm -rf "$home"
  if [ "$captured_a" != "$test_now" ]; then
    printf 'FEHLER snapshots: ohne Konfigordner ging der Stand nicht an A\n'
    return 1
  fi
  printf 'ok     snapshots (ohne Konfigordner zaehlt ~/.claude.json)\n'
}

check_first_seen_survives_unreadable_snapshot || failed=1
check_stray_files_do_not_block_writes || failed=1
check_mail_follows_login || failed=1
check_mail_not_given_to_foreign_owner || failed=1
check_wk_dims_foreign_accounts || failed=1
check_config_dir_owns_reading || failed=1
check_config_dir_keeps_reset_matching || failed=1
check_fresh_login_in_config_dir || failed=1
check_without_config_dir_uses_home || failed=1
exit "$failed"
