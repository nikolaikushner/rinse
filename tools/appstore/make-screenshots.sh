#!/bin/sh
# Builds App Store screenshots from docs/appstore/raw into docs/appstore/screenshots/<lang>/.
# iPhone and iPad shots are drawn by phone.swift (a phone in the picture), Mac ones by frame.swift.
# Sizes: iPhone 6.9" 1320x2868, iPhone 6.3" 1206x2622 (App Store Connect's "medium display" slot),
# iPad 13" 2064x2752, Mac 2880x1800.
# Raw shots (any that are missing are skipped):
#   youtube-<device>-<lang>.png                              ← drawn in docs/appstore/mocks/mock.html
#   web-<phone|mac>-<before|after>-<lang>.png, popup-…       ← drawn in docs/appstore/mocks/news.html
#   (both rendered here, with tools/filters/try-url.swift)
#   app-iphone-<lang>.png                                    ← simulator with -RinseScreenshots
# The video shot is a generic player and the news site is made up, on purpose: no third-party
# logo or UI in App Store screenshots.
set -e
cd "$(dirname "$0")/../.."
raw=docs/appstore/raw
mocks="file://$PWD/docs/appstore/mocks"
shot() { swift tools/filters/try-url.swift "$1" --no-blockers --wait 2 --snapshot "$2" $3 >/dev/null 2>&1; }  # url, out, viewport flags
for lang in en ru; do
  shot "$mocks/mock.html?view=video&layout=phone&lang=$lang" $raw/youtube-iphone-$lang.png --mobile
  shot "$mocks/mock.html?view=video&layout=desktop&lang=$lang" $raw/youtube-mac-$lang.png "--height 720"
  shot "$mocks/news.html?layout=phone&ads=1&lang=$lang" $raw/web-phone-before-$lang.png "--mobile --height 1500"
  shot "$mocks/news.html?layout=phone&ads=0&lang=$lang" $raw/web-phone-after-$lang.png "--mobile --height 1500"
  shot "$mocks/news.html?layout=phone&ads=0&popup=1&lang=$lang" $raw/popup-iphone-$lang.png --mobile
  shot "$mocks/news.html?layout=desktop&ads=1&lang=$lang" $raw/web-mac-before-$lang.png "--height 1180"
  shot "$mocks/news.html?layout=desktop&ads=0&lang=$lang" $raw/web-mac-after-$lang.png "--height 1180"
  shot "$mocks/news.html?layout=desktop&ads=0&popup=1&lang=$lang" $raw/popup-mac-$lang.png "--height 720"
done
frame() { swift tools/appstore/frame.swift "$@" >/dev/null; }

for lang in en ru; do
  out=docs/appstore/screenshots/$lang; mkdir -p "$out"
  if [ "$lang" = en ]; then
    t1="Videos without ads"; t1b="Nothing to skip"; ad="Ad"
    c1="No ads before the video|No ads in the middle|No banners over it"; c2="Ads and trackers blocked"; c3="One purchase: iPhone, iPad, Mac"; c4="No account|No data collected"         s1="Ads cut out before they load"
    t2="Websites without the clutter"; s2="About 143,000 blocking rules"; labels="Without Rinse|With Rinse"
    t3="Off on any site in one tap"; t3mac="Off on any site in one click"; s3="Right from Safari's extensions menu"
    t4="Set up in a minute";          s4="No account. Nothing collected."
  else
    t1="Видео без рекламы"; t1b="Нечего пропускать"; ad="Реклама"
    c1="Без рекламы перед видео|Без вставок в середине|Без баннеров поверх"; c2="Реклама и трекеры заблокированы"; c3="Одна покупка: iPhone, iPad, Mac"; c4="Без аккаунта|Данные не собираются"           s1="Реклама вырезается ещё до загрузки"
    t2="Сайты без лишнего";           s2="Около 143 000 правил блокировки"; labels="Без Rinse|С Rinse"
    t3="Выключается в одно касание";  t3mac="Выключается в один клик"; s3="Прямо из меню расширений Safari"
    t4="Настройка за минуту";         s4="Без аккаунта и сбора данных"
  fi
  for device in iphone iphone63 ipad; do
    case $device in iphone) size=1320x2868 ;; iphone63) size=1206x2622 ;; ipad) size=2064x2752 ;; esac
    phone() { n=$1; shift; swift tools/appstore/phone.swift --size $size --out $out/$device-$n.png "$@" >/dev/null; }
    # 1 and 2 are one picture: a phone lying across both.
    swift tools/appstore/phone.swift --size $size --layout hero --out $out/$device-1.png --out $out/$device-2.png \
      --title "$t1" --subtitle "$s1" --title2 "$t1b" --in $raw/youtube-iphone-$lang.png --bar dark --chips "$c1" --ad "$ad" >/dev/null
    phone 3 --layout pair --title "$t2" --subtitle "$s2" --in $raw/web-phone-before-$lang.png --in $raw/web-phone-after-$lang.png --labels "$labels" --bar light --chips "$c2" --ad "$ad"
    phone 4 --layout bottom --title "$t3" --subtitle "$s3" --in $raw/popup-iphone-$lang.png --bar light --chips "$c3"
    phone 5 --layout top --title "$t4" --subtitle "$s4" --in $raw/app-iphone-$lang.png --tilt -5 --chips "$c4"
  done
  size=2880x1800
  frame --size $size --out $out/mac-1.png --title "$t1" --subtitle "$s1" --in $raw/youtube-mac-$lang.png --tilt -1.5
  frame --size $size --out $out/mac-2.png --title "$t2" --subtitle "$s2" --in $raw/web-mac-before-$lang.png --in $raw/web-mac-after-$lang.png --labels "$labels" --tilt -1
  frame --size $size --out $out/mac-3.png --title "$t3mac" --subtitle "$s3" --in $raw/popup-mac-$lang.png --tilt 1.5
done
find docs/appstore/screenshots -name '*.png' | sort
