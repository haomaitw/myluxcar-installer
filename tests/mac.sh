#!/bin/bash
# macOS 安裝流程自動測試（不需要車輛）：bash tests/mac.sh
cd "$(dirname "$0")" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; mkdir -p "$W/bin" "$W/tools" "$W/tmp" "$W/home"; cp -R fixture "$W/fixture"; cp fake-adb.sh "$W/bin/adb"; chmod +x "$W/bin/adb"
cp fixture/test-key.pem "$W/tools/release-key.pem"
# 以測試金鑰與樣本檔取代雲端，其餘程式碼與正式版相同
sed "s#^BASE=.*#BASE=file://$W/fixture#; s/'=https'/'=file,https'/" ../tools/install-mac.sh > "$W/tools/i.sh"
export FAKE_CAR="$W/car" TMPDIR="$W/tmp" HOME="$W/home" PATH="$W/bin:$PATH"; bad=0; G="$FAKE_CAR/data/local/tmp/n7stage"
t() { local n="$1" rc="$2" want="$3" o r; shift 3; mkdir -p "$FAKE_CAR"; o=$(bash "$W/tools/i.sh" "$@" </dev/null 2>&1); r=$?; if [ $r = "$rc" ] && [[ "$o" == *"$want"* ]]; then echo "OK  $n"; else bad=1; echo "NG  ${n}（${r}）"; echo "$o"; fi; }
# 舊版 bash 會把緊接在變數後的中文併入變數名稱，變數後接中文時一律使用 ${名稱}
if LC_ALL=C grep -nE '\$[A-Za-z_0-9]+[^ -~[:space:]]' ../tools/install-mac.sh ./*.sh ../*.command 2>/dev/null; then bad=1; echo "NG  變數後接中文須使用大括號"; fi
t 檢查連線 0 可以安裝 check
FAKE_GEAR=8 t "非 P 檔不安裝" 1 "P 檔" install
FAKE_VER=99.0.0 t 車機版本較新不覆蓋 1 不需要安裝 install
t 未安裝時不還原 1 不需要還原 restore
rm -rf "$FAKE_CAR"; t 完整安裝 0 安裝完成 install
rm -f "$FAKE_CAR/started" "$FAKE_CAR/pushed" "$G/files/n7d.sh"; t 中斷後續傳 0 安裝完成 install
[ "$(wc -l < "$FAKE_CAR/pushed" | tr -d ' ')" = 3 ] || { bad=1; echo "NG  續傳應只傳缺少的檔案"; }
cp "$W/fixture/stable/install.json" "$W/keep"; sed -i '' 's/1\.0\.3/1.0.4/' "$W/fixture/stable/install.json"; rm -rf "$FAKE_CAR"; t 簽章不符即停止 1 未通過簽章驗證 install
[ ! -e "$FAKE_CAR/pushed" ] || { bad=1; echo "NG  簽章不符時不得傳送檔案"; }
cp "$W/keep" "$W/fixture/stable/install.json"; echo changed > "$(ls -S "$W"/fixture/files/* | head -1)"; t 檔案遭更動即停止 1 無法完整下載 install
[ -z "$(ls "$TMPDIR")" ] || { bad=1; echo "NG  電腦上留有暫存檔"; }
[ $bad = 0 ] && echo 全部通過; exit $bad
