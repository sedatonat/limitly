#!/bin/sh
# Limitly arka plan güncellemesi (Mac).
# macOS LaunchAgent 15 dakikada bir çalıştırır; uygulamada seçilen aralık (15, 30,
# 60 dakika ya da kapalı) dolduysa Claude Code'a en küçük modelle tek kelimelik
# bir soru sorar. Claude Code yanıtla birlikte güncel limiti verir.
# Yalnız limit yüzdeleri bu betiğin klasörüne yazılır. Sohbet kaydedilmez,
# araç, eklenti ya da MCP sunucusu açılmaz; hesap bilgisi okunmaz ya da saklanmaz.
exec 2>/dev/null
dir=$(cd "$(dirname "$0")" && pwd) || exit 0
file="$dir/limits.json"

# Uygulamada seçilen aralık (dakika). 0 = kapalı; dosya yoksa 30.
minutes=$(cat "$dir/refresh-interval" 2>/dev/null)
case "$minutes" in 0) exit 0 ;; 15|30|60) ;; *) minutes=30 ;; esac

# Limit dosyası bu aralıktan daha yeniyse (5 dakika pay) soru sormaya gerek yok.
if [ -f "$file" ] && [ $(( $(date +%s) - $(stat -f %m "$file") )) -lt $(( minutes * 60 - 300 )) ]; then exit 0; fi

claude=""
for c in "$HOME/.local/bin/claude" "$HOME/.claude/local/claude" /opt/homebrew/bin/claude /usr/local/bin/claude; do
  [ -x "$c" ] && claude=$c && break
done
[ -n "$claude" ] || claude=$(/bin/zsh -lc 'command -v claude' 2>/dev/null)
[ -x "$claude" ] || exit 0

cd "$dir" || exit 0
out="$dir/refresh.tmp.$$"
umask 077
"$claude" -p "Reply with: ok" --model haiku --max-turns 1 --tools "" --system-prompt "Reply with: ok" \
  --strict-mcp-config --disable-slash-commands --no-session-persistence --setting-sources "" \
  --output-format stream-json --verbose < /dev/null > "$out" 2>/dev/null &
pid=$!
# En fazla 60 saniye bekle.
( sleep 60; kill "$pid" 2>/dev/null ) &
watchdog=$!
wait "$pid"
kill "$watchdog" 2>/dev/null

line=$(grep '"type":"rate_limit_event"' "$out" | tail -1)
rm -f "$out"
[ -n "$line" ] || exit 0
windows=$(printf '%s' "$line" | /usr/bin/plutil -extract rate_limit_info.unifiedWindows json -o - - 2>/dev/null) || exit 0

LC_ALL=C
json=""
for key in five_hour seven_day; do
  used=$(printf '%s' "$windows" | /usr/bin/plutil -extract "$key.utilization" raw -o - - 2>/dev/null) || continue
  resets=$(printf '%s' "$windows" | /usr/bin/plutil -extract "$key.resetsAt" raw -o - - 2>/dev/null) || continue
  percent=$(awk -v u="$used" 'BEGIN { printf "%.0f", u * 100 }')
  [ -n "$json" ] && json="$json,"
  json="$json\"$key\":{\"used_percentage\":$percent,\"resets_at\":$resets}"
done
[ -n "$json" ] || exit 0
printf '{%s}' "$json" > "$dir/limits.tmp.$$" && mv "$dir/limits.tmp.$$" "$file"
printf 'limitly-refresh\n' > "$dir/last-call"
exit 0
