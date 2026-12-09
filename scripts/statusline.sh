#!/bin/sh
# Limitly durum satırı betiği (Mac).
# Claude Code'un verdiği bilgiden yalnız "rate_limits" bölümünü bu betiğin
# klasörüne yazar. Klasör yolu, sohbet veya anahtar saklanmaz; ağ kullanılmaz.
dir=$(cd "$(dirname "$0")" && pwd) || exit 0
input=$(cat)
umask 077
printf '%s\n' "${CLAUDE_CODE_ENTRYPOINT:-bilinmiyor}" > "$dir/last-call"
limits=$(printf '%s' "$input" | /usr/bin/plutil -extract rate_limits json -o - - 2>/dev/null) || exit 0
# Açık bir oturum, son gerçek isteğindeki (saatler önceki olabilir) limiti tekrar
# tekrar verir. Yalnız rakam değişince yazılır; böylece arka plan güncellemesinin
# yazdığı taze rakam eskisiyle ezilmez.
if [ "$limits" != "$(cat "$dir/statusline-last.json" 2>/dev/null)" ]; then
  printf '%s' "$limits" > "$dir/statusline-last.json"
  printf '%s' "$limits" > "$dir/limits.tmp.$$" && mv "$dir/limits.tmp.$$" "$dir/limits.json"
fi

# Kurulumdan önce kullanıcının kendi durum satırı varsa önce o yazılır, limit sonuna eklenir.
if [ -s "$dir/previous-statusline" ]; then
  own=$(printf '%s' "$input" | /bin/sh -c "$(cat "$dir/previous-statusline")" 2>/dev/null)
  [ -n "$own" ] && printf '%s  ' "$own"
fi

# Dil kurulum komutu üretilirken yazılır (tr | en).
lang=tr
pick() {
  value=$(printf '%s' "$limits" | /usr/bin/plutil -extract "$1.used_percentage" raw -o - - 2>/dev/null) || return 0
  if [ "$lang" = tr ]; then printf '%s %%%.0f  ' "$2" "$value"; else printf '%s %.0f%%  ' "$3" "$value"; fi
}
LC_ALL=C
pick five_hour '5 saat' '5h'
pick seven_day 'hafta' 'week'
exit 0
