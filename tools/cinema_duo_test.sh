#!/bin/bash
cd /c/Users/Admin/rg-wt/stores
rm -f logs/duo_host.log logs/duo_friend.log
timeout 900 bash /c/Users/Admin/rg-wt/g.sh --path . --log-file logs/duo_host.log -- --host --port 24880 --new --nosave --shot ext_cinema_duo_host --cinema-dir C:/Users/Admin/rg-wt/stores/logs/cin_host --cinema-log --window 0,0,960,540 < /dev/null > logs/duo_host_out.log 2>&1 &
HP=$!
for i in $(seq 1 150); do
  grep -q "cleared .* filler" logs/duo_host.log 2>/dev/null && break
  sleep 2
done
sleep 6
timeout 800 bash /c/Users/Admin/rg-wt/g.sh --path . --log-file logs/duo_friend.log -- --join 127.0.0.1:24880 --name Friend --nosave --shot ext_cinema_duo_friend --cinema-dir C:/Users/Admin/rg-wt/stores/logs/cin_friend --cinema-log --window 960,0,960,540 < /dev/null > logs/duo_friend_out.log 2>&1
wait $HP
echo "duo done"
