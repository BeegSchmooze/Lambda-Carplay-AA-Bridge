#!/bin/sh
# Stinger turn-by-turn 1.3 test (update 28): no approach bar while the turn is far. The turn frame's
# bar error is -1 (none) beyond LeafiaBar.WINDOW_M for CarPlay (DiPO LeafiaBar.cpErr) and Android
# Auto (GPM LeafiaAaTurns.sendTurn -> LeafiaBar.farErr). Rebuilds LeafiaBar into the two Stinger trees,
# then both tbt ports (v1.0, v1.1, v1.2 test, v1.2 previous), the multi package and its mocks.
# usage: build_stinger_tbt_u28.sh  (in the leafia container)
set -e
W=/work
cd $W
B=$W/aa-port/bar
SDK=$W/sdk/android-4.4.2/android.jar
T=/tmp/bar28
rm -rf $T && mkdir -p $T/src/g $T/src/d $T/cls $T/dex
sed 's/@PKG@/com.google.android.projection.leafia/' $B/LeafiaBar.java.in > $T/src/g/LeafiaBar.java
sed 's/@PKG@/com.daudio.app.dipo/' $B/LeafiaBar.java.in > $T/src/d/LeafiaBar.java
javac -nowarn -source 7 -target 7 -encoding utf8 -cp $SDK -d $T/cls $T/src/g/LeafiaBar.java $T/src/d/LeafiaBar.java
echo "== off-car check"
java -cp $T/cls com.google.android.projection.leafia.LeafiaBar | tail -3
java -cp $T/cls com.google.android.projection.leafia.LeafiaBar | tail -1 | grep -q "ALL PASS"
java -cp $W/sdk/android-11/lib/d8.jar com.android.tools.r8.D8 --release --min-api 18 --lib $SDK \
    --output $T/dex $(find $T/cls -name '*.class')
java -jar $W/bin/baksmali.jar d -o $T/smali $T/dex/classes.dex
G=com/google/android/projection/leafia
D=com/daudio/app/dipo
BK=$W/build/u28-barerr-backup
for t in stinger-251120 stinger-260507; do
    if [ ! -d $BK/$t ]; then
        mkdir -p $BK/$t
        cp $W/build/$t-gpm15/$G/LeafiaAaTurns.smali $W/build/$t-gpm15/$G/LeafiaBar.smali $BK/$t/
        cp $W/build/$t-dipo18/$D/LeafiaBar.smali $BK/$t/LeafiaBar-dipo.smali
    fi
    cp $T/smali/$G/LeafiaBar.smali $W/build/$t-gpm15/$G/
    cp $T/smali/$D/LeafiaBar.smali $W/build/$t-dipo18/$D/
    python3 $B/hooks28_barerr.py $W/build/$t-gpm15
    echo "== $t refs"
    python3 $W/tools-g70/check_refs.py $W/build/$t-gpm15 $W/fwsmali $W/build/$t-gpm15/$G/LeafiaBar.smali $W/build/$t-gpm15/$G/LeafiaAaTurns.smali | tail -1
    python3 $W/tools-g70/check_refs.py $W/build/$t-dipo18 $W/fwsmali $W/build/$t-dipo18/$D/LeafiaBar.smali $W/build/$t-dipo18/$D/LeafiaCpTurn.smali | tail -1
done
sh ports/build_tbt_port.sh stinger-251120 CKPE23.USA.0000.V014.011.251120 > /tmp/t28-st-251120.txt 2>&1
sh ports/build_tbt_port.sh stinger-260507 CKPE23.USA.0000.V015.012.260507 > /tmp/t28-st-260507.txt 2>&1
for fw in 251120 260507; do
    echo "== $fw: $(grep -c '^0 problems' /tmp/t28-st-$fw.txt) clean checks"
    grep -iE 'problem|error|FAIL' /tmp/t28-st-$fw.txt | grep -v '^0 problems' | head -5
    python3 ports/set_tbt_prev.py release-stinger-$fw-tbt prev/stinger-tbt-v10/pkg/firmware/$fw/sums.sh \
        prev/stinger-tbt-v11/firmware/$fw/sums.sh prev/stinger-tbt-v12t/firmware/$fw/sums.sh \
        prev/stinger-tbt-v12/firmware/$fw/sums.sh
    grep -c farErr build/stinger-$fw-tbt-gpm/$G/LeafiaAaTurns.smali
done
rm -rf release-stinger-tbt-v13t
python3 ports/build_tbt_multi.py release-stinger-tbt-v13t "Kia Stinger turn-by-turn" 251120=release-stinger-251120-tbt 260507=release-stinger-260507-tbt
md5sum release-stinger-tbt-v13t/dist/packages/stinger.tbt.zip
TBT_MULTI=$W/release-stinger-tbt-v13t sh ports/mock_tbt_multi.sh
