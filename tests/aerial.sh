#!/bin/bash

# Tests for bin/aerial. Run: tests/aerial.sh
# Each test uses a temporary home and stub commands. No test uses the network, the shell, or your settings.

set -uo pipefail

repo=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)
all=$(mktemp -d /tmp/aerial-tests.XXXXXX) || exit 1
failures=0

check() {
  local name=$1 expected=$2 actual=$3
  if [[ $actual == "$expected" ]]; then
    echo "ok    $name"
  else
    echo "FAIL  $name: expected '$expected', got '$actual'"
    failures=$((failures + 1))
  fi
}

# Make a new folder for one test: a home, a copy of the plugin with a stub player, and the stub commands.
setup_home() {
  work=$(mktemp -d "$all/XXXXXX") || exit 1
  cache="$work/home/.cache/omarchy-aerial"
  mkdir -p "$work/home" "$work/plugin/bin" "$work/plugin/certs" "$work/stubs"
  cp "$repo/bin/aerial" "$work/plugin/bin/"
  printf '#!/bin/bash\necho started >>"%s/player.log"\n' "$work/home" >"$work/plugin/bin/aerial-screensaver"
  : >"$work/plugin/certs/apple-root-ca.pem"

  # Apple's archive has files with the date 2022. The stub makes the same type of archive.
  cat >"$work/stubs/curl" <<'STUB'
#!/bin/bash
echo call >>"$HOME/curl.log"
[[ -f $HOME/offline ]] && exit 6
while (($#)); do [[ $1 == -o ]] && out=$2; shift; done
src=$(mktemp -d "$HOME/archive.XXXXXX")
mkdir -p "$src/TVIdleScreenStrings.bundle/en.lproj"
echo '{"categories":[{"id":"c1","localizedNameKey":"AerialCategoryCities"}],"assets":[{"shotID":"A_1","accessibilityLabel":"Dubai","categories":["c1"],"pointsOfInterest":{"0":"P0"},"url-4K-SDR":"https://sylvan.apple.com/a.mov","url-1080-SDR":"https://sylvan.apple.com/b.mov"}]}' >"$src/entries.json"
python3 -I -c 'import plistlib, sys; plistlib.dump({"P0": "Dubai Marina"}, open(sys.argv[1], "wb"))' "$src/TVIdleScreenStrings.bundle/en.lproj/Localizable.nocache.strings"
find "$src" -exec touch -d 2022-04-20 {} +
tar -cf "$out" -C "$src" entries.json TVIdleScreenStrings.bundle
STUB
  cat >"$work/stubs/omarchy-shell" <<'STUB'
#!/bin/bash
case "$1 $2" in
"lock isLocked") cat "$HOME/locked" 2>/dev/null || echo false ;;
"idle status") cat "$HOME/idle.json" 2>/dev/null || echo '{"stayAwake":false,"appInhibitors":[]}' ;;
esac
STUB
  printf '#!/bin/bash\n' >"$work/stubs/omarchy-notification-send"
  # pkill returns 1 when no process matches. The stub does the same, and it closes nothing.
  printf '#!/bin/bash\necho "$*" >>"$HOME/pkill.log"\nexit 1\n' >"$work/stubs/pkill"
  # The stub pgrep finds a player only when the file "playing" exists.
  printf '#!/bin/bash\necho "$*" >>"$HOME/pgrep.log"\n[[ -f $HOME/playing ]]\n' >"$work/stubs/pgrep"
  printf '#!/bin/bash\necho locked >>"$HOME/lock.log"\n' >"$work/stubs/omarchy-system-lock"
  chmod +x "$work/stubs"/* "$work/plugin/bin"/*
}

aerial() {
  env -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME \
    HOME="$work/home" PATH="$work/stubs:/usr/bin" "$work/plugin/bin/aerial" "$@"
}

enable() { mkdir -p "$work/home/.config/omarchy-aerial" && touch "$work/home/.config/omarchy-aerial/enabled"; }
downloads() { wc -l <"$work/home/curl.log" 2>/dev/null || echo 0; }
locks() { [[ -f $work/home/lock.log ]] && wc -l <"$work/home/lock.log" || echo 0; }
starts() { [[ -f $work/home/player.log ]] && wc -l <"$work/home/player.log" || echo 0; }

# --- The video list

setup_home
aerial state >"$work/first.json"
aerial state >/dev/null
aerial state >/dev/null
check "the video list downloads one time, although the files in the archive are old" 1 "$(downloads)"
check "the state has the video and its place" "Dubai|Dubai Marina" "$(jq -r '.videos[0] | .name + "|" + .description' "$work/first.json")"
check "no temporary folder stays in the cache" "" "$(find "$cache" -maxdepth 1 -name 'manifest.*')"

touch -d '31 days ago' "$cache/entries.json"
aerial state >/dev/null
check "a list that is older than 30 days downloads again" 2 "$(downloads)"

touch -d '31 days ago' "$cache/entries.json"
touch "$work/home/offline"
aerial state >"$work/offline.json"
aerial state >/dev/null
check "after a failed download, the next state does not try again immediately" 3 "$(downloads)"
check "the old list continues to work offline" "Dubai" "$(jq -r '.videos[0].name' "$work/offline.json")"

setup_home
mkdir -p "$cache/manifest.old123"
touch -d '2 hours ago' "$cache/manifest.old123"
aerial state >/dev/null
check "folders from an interrupted download are deleted" "" "$(find "$cache" -maxdepth 1 -name 'manifest.*')"

# --- The idle start

setup_home
aerial launch
check "a disabled Aerial does not start" "0 0" "$? $(starts)"

setup_home; enable
aerial launch
check "an enabled Aerial starts" "0 1" "$? $(starts)"

setup_home; enable
echo true >"$work/home/locked"
aerial launch
check "Aerial does not start on a locked session" "0 0" "$? $(starts)"

setup_home; enable
echo '{"stayAwake":true,"appInhibitors":[]}' >"$work/home/idle.json"
aerial launch
check "Stay Awake delays the start" "75 0" "$? $(starts)"

setup_home; enable
echo '{"stayAwake":false,"appInhibitors":[{"app":"Vivaldi"}]}' >"$work/home/idle.json"
aerial launch
check "an app that keeps the screen on delays the start" "75 0" "$? $(starts)"

setup_home; enable
echo '{"stayAwake":false}' >"$work/home/idle.json"
aerial launch
check "Omarchy 4.5, which reports no inhibitors, starts Aerial" "0 1" "$? $(starts)"

setup_home; enable
: >"$work/home/idle.json"
aerial launch
check "Aerial starts when the idle service does not answer" "0 1" "$? $(starts)"

# --- The lock while Aerial plays

setup_home; touch "$work/home/playing"
aerial lock-if-playing
check "the session locks while Aerial plays" "0 1" "$? $(locks)"

setup_home
aerial lock-if-playing
check "the Omarchy idle service locks when Aerial does not play" "0 0" "$? $(locks)"

setup_home; touch "$work/home/playing"
echo true >"$work/home/locked"
aerial lock-if-playing
check "a locked session does not lock again" "0 0" "$? $(locks)"

setup_home; touch "$work/home/playing"
echo '{"stayAwake":true,"appInhibitors":[]}' >"$work/home/idle.json"
aerial lock-if-playing
check "Stay Awake prevents the lock" "0 0" "$? $(locks)"

# --- The stop

setup_home
aerial stop
check "stop closes the player windows" 0 "$?"
pattern=$(sed -n 's/^-f -- //p' "$work/home/pkill.log" 2>/dev/null)
matches() { [[ -n $pattern ]] && grep -qE -- "$pattern" <<<"$1" && echo yes || echo no; }
check "the pattern finds the player" yes "$(matches 'mpv --no-config --wayland-app-id=org.omarchy.screensaver --title=Aerial')"
check "the pattern ignores an editor or a shell that has the class name" no "$(matches 'bash -c grep org.omarchy.screensaver README.md')"

echo
if ((failures == 0)); then
  echo "All tests passed."
else
  echo "Failed: $failures. The files of each test are in $all."
fi
exit $((failures > 0))
