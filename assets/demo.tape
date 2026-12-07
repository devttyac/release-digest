Output assets/demo.gif
Set Shell "bash"
Set FontSize 14
Set Width 960
Set Height 540
Set Theme "Catppuccin Mocha"

Hide
Type "export PS1='$ '"
Enter
Type "cat << 'EOF' > /tmp/demo-digest.json"
Enter
Type '{"month":"2026-12","games":[{"title":"Example Quest","release_date":"2026-12-12","popularity_rank":1,"top_pick":true,"platforms":["PC","Linux"],"overview":"Offline sample card rendered into inline email HTML."}],"movies":[{"title":"Winter Horizon","release_date":"2026-12-18","popularity_rank":1,"top_pick":true,"overview":"Theatrical release sample with word-boundary clamping."}],"tv":[],"anime":[]}'
Enter
Type "EOF"
Enter
Type "clear"
Enter
Show

Type "python3 render_digest.py --help | head -n 6"
Enter
Sleep 1.5s

Type "python3 render_digest.py /tmp/demo-digest.json --out /tmp/demo-digest.html"
Enter
Sleep 1.5s

Type "wc -c /tmp/demo-digest.html && grep -c 'Top Pick' /tmp/demo-digest.html"
Enter
Sleep 2.5s

Hide
Type "rm -f /tmp/demo-digest.json /tmp/demo-digest.html"
Enter
