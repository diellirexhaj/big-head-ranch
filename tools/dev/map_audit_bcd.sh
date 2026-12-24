#!/bin/bash
# The new map's audit on what the map builders have built so far: merges full/mapb, full/mapc, full/mapd onto this
# branch in a throw-away commit (tmp/audit-bcd, no checkout until it runs), checks it out, runs the audit in ONE
# slot of the queue, and goes back to the branch it came from.   bash tools/dev/map_audit_bcd.sh
cd "$(dirname "$0")/../.." || exit 1
[ -f logs/skip_audit ] && { echo "audit skipped (logs/skip_audit exists)"; exit 0; }
G=/c/Users/Admin/Godot/4.7.2/Godot_v4.7.2-stable_win64_console.exe
back=$(git rev-parse --abbrev-ref HEAD)
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then echo "commit first"; exit 1; fi
prev=$(git rev-parse HEAD)
for b in mapb mapc mapd; do
	out=$(git merge-tree --write-tree "$prev" "full/$b")
	tree=$(echo "$out" | head -1)
	c=$(git commit-tree "$tree" -p "$prev" -p "full/$b" -m "tmp audit merge $b")
	if [ "$(echo "$out" | wc -l)" -gt 1 ]; then
		# conflicts are only tour hooks side by side in scenes/main.gd: keep both
		f=$(mktemp)
		git show "$c:scenes/main.gd" | grep -v -E "^(<<<<<<< |=======$|>>>>>>> )" > "$f"
		blob=$(git hash-object -w "$f")
		export GIT_INDEX_FILE=$(mktemp -u)
		git read-tree "$c"
		git update-index --cacheinfo "100644,$blob,scenes/main.gd"
		tree=$(git write-tree)
		unset GIT_INDEX_FILE
		c=$(git commit-tree "$tree" -p "$prev" -p "full/$b" -m "tmp audit merge $b (tour hooks kept side by side)")
	fi
	prev=$c
done
git branch -f tmp/audit-bcd "$prev"
git checkout -q -f tmp/audit-bcd || exit 1   # -f: the builders track .import files this seat has untracked
echo "on tmp/audit-bcd $(git rev-parse --short HEAD) $(date +%H:%M:%S)"
if [ "$1" = "inslot" ]; then   # called by a command that already holds a slot of the queue
	"$G" --headless --path . --import < /dev/null > logs/map_import_bcd.log 2>&1
	bash tools/dev/map_batch.sh audit
else
	bash /e/rg-wt/gslot.sh map bash -c "\"$G\" --headless --path . --import < /dev/null > logs/map_import_bcd.log 2>&1; bash tools/dev/map_batch.sh audit"
fi
git checkout -q -f "$back"
echo "back on $back $(date +%H:%M:%S)"
grep -E "^\[mapaudit\] [a-z]+ +\||NEW MAP|timing|DONE" logs/map_audit_new.log | head -40
echo "error lines: $(grep -c -E 'SCRIPT ERROR|Parse Error|Failed to load' logs/map_audit_new.log)"
grep -E "SCRIPT ERROR|Parse Error|Failed to load" -A3 logs/map_audit_new.log | head -30
