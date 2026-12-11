#!/bin/sh
# Stinger wireless 1.2 test (update 30): v1.1 + LeafiaApRetry in GPM (wireless Android Auto at car
# start: re-send "ready" once the projection hotspot is up; AA-AUTO-1/2 captures 2026-12-09).
# Starts from the current build/stinger-260507-* trees (= v1.1; the G70 trees have moved on since),
# adds the hook to GPM only, then runs the packaging half of build_stinger_260507.sh with v1.1 added
# to the builds an install may replace.
# usage: build_stinger_260507_u30.sh  (in the leafia container)
set -e
W=/work
cd $W
PORT=stinger-260507
R=$W/release-$PORT
# v1.1 as released, once (its SUM_NEW_* become SUM_PREV_*)
if [ ! -d prev/stinger260507-wl-v11 ]; then
    cp -r $R/pkg prev/stinger260507-wl-v11
fi
SDK=$W/sdk/android-4.4.2/android.jar
T=/tmp/apretry
rm -rf $T && mkdir -p $T/cls $T/dex
javac -nowarn -source 7 -target 7 -encoding utf8 -cp $SDK -d $T/cls $W/aa-port/apretry/LeafiaApRetry.java
java -cp $W/sdk/android-11/lib/d8.jar com.android.tools.r8.D8 --release --min-api 18 --lib $SDK \
    --output $T/dex $(find $T/cls -name '*.class')
java -jar $W/bin/baksmali.jar d -o $T/smali $T/dex/classes.dex
S=com/google/android/projection/service
G=build/$PORT-gpm15
[ -d build/u30-backup ] || { mkdir -p build/u30-backup; cp $G/$S/GalReceiverService.smali build/u30-backup/; }
cp $T/smali/$S/LeafiaApRetry*.smali $G/$S/
python3 $W/aa-port/apretry/hooks30_apretry.py $G
python3 $W/tools-g70/check_refs.py $G $W/fwsmali $G/$S/LeafiaApRetry.smali $G/$S/GalReceiverService.smali | tail -1
# the packaging half of build_stinger_260507.sh, with v1.1 added to the previous builds
B=/tmp/stinger-u30-pack.sh
{
    echo 'set -e'; echo 'W=/work'; echo 'cd $W'; echo "PORT=$PORT"
    sed -n '/^sh ports\/build_port.sh \$PORT/,$p' $W/ports/build_stinger_260507.sh |
        sed 's#\$W/prev/stinger260507-wl-t10/scripts/common.sh <<#$W/prev/stinger260507-wl-t10/scripts/common.sh $W/prev/stinger260507-wl-t11/scripts/common.sh $W/prev/stinger260507-wl-v11/scripts/common.sh <<#'
} > $B
grep -q 'wl-v11/scripts/common.sh <<' $B || { echo 'prev list not extended'; exit 1; }
sh $B
grep -q reset_aa_key $R/pkg/scripts/common.sh || { echo 'AA key reset missing'; exit 1; }
grep '^SUM_NEW_' $R/pkg/scripts/common.sh
