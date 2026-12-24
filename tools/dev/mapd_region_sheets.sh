#!/bin/bash
# mapd seat: contact sheets of the region tour (one sheet per district: top, walk, car, front, over).
cd "$(dirname "$0")/../../shots/full" || exit 1
for v in riverside_house pinewood_house maple_house oldtown_shop downtown_block works_big valley_rural ruins_ruin downtown_pocket riverside_block; do
	python ../../tools/dev/mapd_sheet.py "sheet_$v.jpg" 3 640 "mapd_${v}_top.png" "mapd_${v}_walk.png" "mapd_${v}_car.png" "mapd_${v}_front.png" "mapd_${v}_over.png" > /dev/null
done
ls sheet_*.jpg
