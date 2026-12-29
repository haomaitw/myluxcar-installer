#!/bin/bash
# MyLuxCar 個人化介面 安裝程式（macOS）
#   install-mac.sh install   安裝或更新
#   install-mac.sh check     只檢查連線與車機，不做任何變更
#   install-mac.sh restore   移除並還原原廠介面
# 流程：檢查車機 → 取得安裝清單並驗證簽章 → 逐檔下載、核對、傳入車機後立即刪除 → 由車機自行安裝。
set -u
cd "$(dirname "$0")" || exit 1
MODE="${1:-install}"
BASE=https://ota.howard.taipei/n7-ivi
S=/data/local/tmp/n7stage
D=/data/local/tmp/n7mod
SUPPORT="$HOME/Library/Application Support/MyLuxCar-Installer"
T=$(mktemp -d "${TMPDIR:-/tmp}/mlc.XXXXXX") || exit 1
chmod 700 "$T"
trap 'rm -rf "$T"' EXIT
trap 'exit 130' INT TERM HUP
ADB=adb

die() { printf '\n✕ %s\n' "$1"; exit 1; }
car() { "$ADB" shell "$1" </dev/null 2>/dev/null | tr -d '\r'; }
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

find_adb() {
    if [ -x "$SUPPORT/platform-tools/adb" ]; then ADB="$SUPPORT/platform-tools/adb"; return; fi
    for a in "$(command -v adb 2>/dev/null)" "$HOME/Library/Android/sdk/platform-tools/adb" /opt/homebrew/bin/adb /usr/local/bin/adb; do
        [ -n "$a" ] && [ -x "$a" ] && { ADB="$a"; return; }
    done
    echo "首次使用：正在由 Google 官方網站下載 Android 連線工具……"
    mkdir -p "$SUPPORT" || die "無法建立資料夾：$SUPPORT"
    curl -fsSL --retry 3 -o "$T/pt.zip" https://dl.google.com/android/repository/platform-tools-latest-darwin.zip \
        && unzip -q -o "$T/pt.zip" -d "$SUPPORT" || die "下載連線工具失敗，請確認電腦已連上網路後再試。"
    rm -f "$T/pt.zip"; ADB="$SUPPORT/platform-tools/adb"
    [ -x "$ADB" ] || die "連線工具不完整，請再執行一次。"
}

pick_car() {   # 同時接著手機時，只選車機
    "$ADB" start-server >/dev/null 2>&1
    local s found="" state=""
    while read -r s state _; do
        [ -n "$s" ] || continue
        [ "$state" = unauthorized ] && die "車機尚未允許這台電腦連線，請在車機畫面上按「允許」後再試。"
        [ "$state" = device ] || continue
        [ "$("$ADB" -s "$s" shell getprop ro.product.model </dev/null 2>/dev/null | tr -d ' \r')" = HA200 ] || continue
        [ -z "$found" ] || die "偵測到兩台以上的車機，請只連接一台。"
        found="$s"
    done < <("$ADB" devices | tail -n +2)
    [ -n "$found" ] || die "找不到適用的車機（型號 HA200）。請確認傳輸線已接妥、車輛已上電，且已開啟車機的電腦連線。"
    export ANDROID_SERIAL="$found"
}

check_car() {
    echo "[1/4] 檢查車機……"
    car "su 0 id" | grep -q 'uid=0' || die "這台車機目前無法取得安裝所需的權限。"
    [ "$(car 'getprop ro.adb.secure')" != 1 ] || die "這台車機重新開機後無法自動啟動個人化介面，目前不支援安裝。"
    car "pm list users" | grep -q 'UserInfo{10:' || die "這台車機的使用者設定與已驗證的車輛不同，目前不支援安裝。"
    car "cmd car_service get-property-value 0x11400400" | grep -q 'int32Values: \[4\]' || die "請將車輛停妥並排入 P 檔後再試。"
    echo "[1/4] 檢查車機……完成"
}

newer() {   # newer A B：A 是否比 B 新
    [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)" = "$1" ]
}

get_manifest() {
    echo "[2/4] 取得安裝清單……"
    curl -fsSL --retry 3 --proto '=https' -o "$T/m.json" "$BASE/stable/install.json" \
        && curl -fsSL --retry 3 --proto '=https' -o "$T/m.sig" "$BASE/stable/install.sig" \
        || die "無法連上下載伺服器，請確認網路後再試。車機沒有任何變更。"
    /usr/bin/openssl dgst -sha256 -verify release-key.pem -signature "$T/m.sig" "$T/m.json" >/dev/null 2>&1 \
        || die "安裝清單未通過簽章驗證，已停止。車機沒有任何變更。"
    # 簽章通過後才解析；路徑與網址另外再檢查一次
    /usr/bin/osascript -l JavaScript - "$T/m.json" > "$T/list" <<'JS' || die "安裝清單格式不正確，已停止。"
ObjC.import('Foundation');
function run(a) {
  const j = JSON.parse(ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(a[0], $.NSUTF8StringEncoding, null)));
  const out = ['V ' + j.version];
  for (const f of j.files) {
    if (!/^[A-Za-z0-9_][A-Za-z0-9_.\/+@-]*$/.test(f.dest) || f.dest.split('/').includes('..')) throw new Error('dest');
    if (!/^[0-9a-f]{64}$/.test(f.sha256) || !f.url.endsWith('/n7-ivi/files/' + f.sha256) || !f.url.startsWith('https://ota.howard.taipei/')) throw new Error('url');
    out.push(['F', f.sha256, f.size, f.dest].join(' '));
  }
  return out.join('\n');
}
JS
    VER=$(sed -n 's/^V //p' "$T/list")
    grep '^F ' "$T/list" | cut -d' ' -f2- > "$T/files"
    TOTAL=$(wc -l < "$T/files" | tr -d ' '); KB=$(awk '{s+=$2} END{printf "%d", s/1024}' "$T/files")
    [ "$TOTAL" -gt 0 ] || die "安裝清單沒有內容，已停止。"
    local cur; cur=$(car "su 0 cat $D/version" | tr -cd '0-9.')
    if [ -n "$cur" ] && newer "$cur" "$VER"; then die "車機目前為 ${cur}，比公開版本 $VER 新，不需要安裝。"; fi
    echo "[2/4] 取得安裝清單……完成（版本 ${VER}，$TOTAL 個檔案，約 $((KB / 1024)) MB）"
}

send_files() {
    local free; free=$(car "df -k /data | tail -1" | awk '{print $4}')
    [ "${free:-0}" -ge $((KB * 2 + 307200)) ] || die "車機剩餘空間不足，請先移除不使用的應用程式。"
    car "su 0 sh -c 'mkdir -p $S && chown -R 2000:2000 $S && chmod 755 $S'" >/dev/null
    awk '{print $3}' "$T/files" | grep / | sed 's#/[^/]*$##' | sort -u | sed "s#^#mkdir -p $S/#" > "$T/mk.sh"
    awk '{print $1" "$3}' "$T/files" > "$T/payload.sha256"
    "$ADB" push "$T/mk.sh" "$S/.mk.sh" >/dev/null 2>&1 && car "sh $S/.mk.sh; rm -f $S/.mk.sh" >/dev/null \
        && "$ADB" push "$T/payload.sha256" "$S/payload.sha256" >/dev/null 2>&1 || die "傳送失敗，請確認傳輸線後再試。車機沒有任何變更。"
    car "cd $S && find . -type f -exec sha256sum {} +" | sed 's#  *\./# #' > "$T/have"   # 已傳過的不重傳
    local h z p n=0 try ok f="$T/part"
    while read -r h z p; do
        n=$((n + 1)); printf '\r[3/4] 下載並傳送：%d / %d ' "$n" "$TOTAL"
        grep -qxF "$h $p" "$T/have" && continue
        ok=0
        for try in 1 2 3; do
            rm -f "$f"
            curl -fsSL --retry 2 --proto '=https' -o "$f" "$BASE/files/$h" </dev/null || continue
            [ "$(sha "$f")" = "$h" ] || continue
            "$ADB" push "$f" "$S/$p" </dev/null >/dev/null 2>&1 && { ok=1; break; }
            "$ADB" get-state </dev/null >/dev/null 2>&1 || { rm -f "$f"; die "傳輸線中斷。車機沒有任何變更；重新接妥後再執行一次，已傳送的檔案不會重傳。"; }
        done
        rm -f "$f"
        [ "$ok" = 1 ] || die "檔案無法完整下載或傳送，請確認網路與傳輸線後再試。車機沒有任何變更。"
    done < "$T/files"
    echo
    car "su 0 sh $S/install_device.sh --check-stage" | grep -q '^N7STAGE ok' || die "傳送內容核對未通過，請再執行一次。車機沒有任何變更。"
    echo "[3/4] 下載並傳送……完成（電腦上的暫存檔已清除）"
}

status() { local l; l=$(car "su 0 sh $S/install_device.sh --status" | grep '^N7STATUS ' | tail -1); ST=$(echo "$l" | cut -d' ' -f2); MSG=$(echo "$l" | cut -d' ' -f3-); }

save_log() {
    local o; o="$HOME/Desktop/MyLuxCar-安裝紀錄-$(date +%Y%m%d-%H%M%S).txt"
    { echo "版本 ${VER:-}"; car "getprop ro.vendor.fxivi.version; df -k /data | tail -1"; car "su 0 cat $S/install.log" | grep -viE 'psk|passphrase|mPassword'; car "su 0 cat $S/install_result"; } > "$o" 2>/dev/null
    echo "安裝紀錄已存於桌面：$(basename "$o")"
}

watch_car() {
    local last="" i=0
    while :; do
        sleep 3; i=$((i + 1))
        "$ADB" get-state >/dev/null 2>&1 || { echo; echo "傳輸線已拔除。車機會自行完成安裝；若未成功，將自動恢復原狀。"; return 0; }
        status
        case "$ST" in
            run) [ "$MSG" = "$last" ] || { echo "      車機：$MSG"; last="$MSG"; }; [ "$i" -le 400 ] || { echo "安裝時間超過預期。"; save_log; return 1; } ;;
            ok) printf '\n[4/4] 安裝完成，可以拔除傳輸線。車機畫面將於數秒內載入。\n'; return 0 ;;
            reverted) printf '\n✕ 安裝未完成，車機已自動恢復原狀。\n原因：%s\n' "$MSG"; save_log; return 1 ;;
            fail) die "未安裝：${MSG}。車機沒有任何變更。" ;;
            *) [ "$i" -le 10 ] || { echo "車機的安裝程序未啟動。"; save_log; return 1; } ;;
        esac
    done
}

restore() {
    car "su 0 test -f $D/n7-ivi-restore.sh && echo yes" | grep -q yes || die "這台車機沒有安裝個人化介面，不需要還原。"
    printf '即將移除個人化介面與其設定，並恢復原廠介面。輸入 YES 後按 Enter 繼續：'
    read -r a; [ "$a" = YES ] || { echo "已取消，車機沒有任何變更。"; return 0; }
    car "su 0 cp $D/n7-ivi-restore.sh /data/local/tmp/n7-ivi-restore.sh" >/dev/null
    echo "還原中，約需 1 至 2 分鐘，請勿拔除傳輸線……"
    car "su 0 sh /data/local/tmp/n7-ivi-restore.sh" > "$T/restore.log"
    car "su 0 rm -f /data/local/tmp/n7-ivi-restore.sh" >/dev/null
    car "su 0 test -f $D/n7mod.dex && echo yes" | grep -q yes && die "還原未完成，請確認傳輸線後再執行一次。"
    echo "還原完成，請重新啟動車機。"
}

echo "MyLuxCar 個人化介面 安裝程式"; echo
find_adb; pick_car
case "$MODE" in
    restore) restore; exit $? ;;
    check) check_car; printf '\n連線與車機檢查皆通過，可以安裝。本次未做任何變更。\n'; exit 0 ;;
    install) ;;
    *) die "用法：install-mac.sh install｜check｜restore" ;;
esac
check_car
status
if [ "$ST" = run ]; then echo "車機正在安裝中，接著顯示進度。"; watch_car; exit $?; fi
get_manifest
send_files
echo "[4/4] 車機安裝中（此時起可拔除傳輸線，車機會自行完成）"
car "su 0 sh -c 'rm -f $S/install_result $S/install.log; cd /; setsid sh $S/install_device.sh --tier full --from-pc --isolate-cf no --sysui yes --channel stable </dev/null >$S/install.log 2>&1 &'" >/dev/null
watch_car
