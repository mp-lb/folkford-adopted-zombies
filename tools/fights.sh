#!/bin/bash
# Simulates 24 fights in four processes and sums them up. Takes under a minute.
cd "$(dirname "$0")/.."; O=$(mktemp -d); p=()
for k in 0 1 2 3; do "${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}" --headless --fixed-fps 60 --path godot -s tests/fights.gd -- first=$((1+k*6)) count=6 > "$O/$k" 2>&1 & p+=($!); done; wait "${p[@]}"
cat "$O"/* | grep -E 'SCRIPT ERROR|res://' | sort | uniq -c | head
cat "$O"/* | node -e '
const r=require("fs").readFileSync(0,"utf8").split("\n").filter(l=>l.startsWith("FIGHT")).map(l=>JSON.parse(l.slice(6))), med=k=>r.map(x=>x[k]).sort((a,b)=>a-b)[r.length>>1], n=f=>r.filter(f).length
for(const x of r) console.log(String(x.seed).padStart(3), x.won?"won ":"lost", String(x.secs).padStart(6)+" s", "contact",String(x.contact).padStart(5), "left",x.left, "sides",x.seen_from, "closest",String(x.closest).padStart(5), "shots",String(x.shots).padStart(4),"near",String(x.near).padStart(3),"hits",x.hits, x.plans.join(" > "))
let bad=0; const ok=(w,p,g)=>{if(!p)bad++;console.log(p?"ok   ":"FAIL ",w,p?"":g)}
ok("every fight ran",r.length===24,r.length); ok("no two fights went the same way",new Set(r.map(x=>x.plans.join()+x.secs)).size===r.length)
ok("all five plans get used",new Set(r.flatMap(x=>x.plans)).size===5); ok("at least 14 different openings or sequences",new Set(r.map(x=>x.plans.slice(0,3).join())).size>=14,new Set(r.map(x=>x.plans.slice(0,3).join())).size)
ok("attacked from two or more sides in most fights",n(x=>x.seen_from>1)>=13,n(x=>x.seen_from>1)); ok("typical fight lasts 25 to 90 s",med("secs")>=25&&med("secs")<=90,med("secs")); ok("neither side always wins",n(x=>x.won)>=5&&n(x=>x.won)<=19,n(x=>x.won)); ok("nobody gets stuck",Math.max(...r.map(x=>x.stuck))<3,r.map(x=>x.stuck))
console.log("median",med("secs"),"s, won",n(x=>x.won),"of",r.length); console.log(bad?"FAILED "+bad:"ALL PASSED")'; rm -rf "$O"
