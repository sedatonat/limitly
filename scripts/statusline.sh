#!/bin/sh
# Claude Token Meter durum satırı betiği (Mac).
# Claude Code'un verdiği bilgiden yalnız "rate_limits" bölümünü bu betiğin
# klasörüne yazar. Klasör yolu, sohbet veya anahtar saklanmaz; ağ kullanılmaz.
dir=$(cd "$(dirname "$0")" && pwd) || exit 0
input=$(cat)
umask 077
printf '%s\n' "${CLAUDE_CODE_ENTRYPOINT:-bilinmiyor}" > "$dir/last-call"
limits=$(printf '%s' "$input" | /usr/bin/plutil -extract rate_limits json -o - - 2>/dev/null) || exit 0
printf '%s' "$limits" > "$dir/limits.tmp.$$" && mv "$dir/limits.tmp.$$" "$dir/limits.json"

pick() {
  value=$(printf '%s' "$limits" | /usr/bin/plutil -extract "$1.used_percentage" raw -o - - 2>/dev/null) &&
    printf '%s %%%.0f  ' "$2" "$value"
}
LC_ALL=C
pick five_hour '5 saat'
pick seven_day 'hafta'
exit 0
