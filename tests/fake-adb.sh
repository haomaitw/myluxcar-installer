#!/bin/bash
# 測試用：以資料夾模擬車機
R="$FAKE_CAR"; SER=$ANDROID_SERIAL; [ "$1" = -s ] && { SER=$2; shift 2; }
case "$1" in
 start-server) ;; get-state) [ -f "$R/unplugged" ] && exit 1; echo device ;;
 devices) printf 'List of devices attached\nPHONE1\tdevice\nCAR1\tdevice\n\n' ;;
 push) d="$R$3"; mkdir -p "$(dirname "$d")"; cp "$2" "$d"; echo "$3" >> "$R/pushed" ;;
 shell) c="${*:2}"; echo "$c" >> "$R/log"; case "$c" in
  *ro.product.model*) [ "$SER" = CAR1 ] && echo HA200 || echo Pixel ;;
  "su 0 id") echo 'uid=0(root)';; *adb.secure*) echo 0;; *"list users"*) echo ' UserInfo{10:Driver:13} running';;
  *0x11400400*) echo "int32Values: [${FAKE_GEAR:-4}]";; *"cat /data/local/tmp/n7mod/version"*) echo "${FAKE_VER:-}";;
  *"df -k"*) echo '/dev/x 90000000 100 80000000 1% /data';;
  "sh /data/local/tmp/n7stage/.mk.sh"*) sed "s#mkdir -p /#mkdir -p $R/#" "$R/data/local/tmp/n7stage/.mk.sh" | sh; rm "$R/data/local/tmp/n7stage/.mk.sh";;
  *sha256sum*) (cd "$R/data/local/tmp/n7stage" 2>/dev/null && find . -type f -exec shasum -a 256 {} +);;
  *--check-stage*) (cd "$R/data/local/tmp/n7stage" && sed 's/ /  /' payload.sha256 | shasum -a 256 -c --status) && echo 'N7STAGE ok 0' || echo 'N7STAGE bad 1';;
  *--status*) if [ -f "$R/started" ]; then n=$(cat "$R/started"); echo $((n+1)) > "$R/started"; [ $n -lt 2 ] && echo "N7STATUS run 3/9 安裝檔案" || echo "N7STATUS ok 1.0.3"; else echo 'N7STATUS none'; fi;;
  *setsid*) echo 0 > "$R/started";; esac;;
esac
