#!/bin/bash
# Simulates 24 missions with six different habits and checks 40 maps. Takes about 45 seconds.
cd "$(dirname "$0")/.."; O=$(mktemp -d); G="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"; p=()
"$G" --headless --path godot -s tests/missions.gd -- maps=40 > "$O/maps" 2>&1 & p+=($!)
for k in 0 1 2 3 4 5 6 7; do "$G" --headless --fixed-fps 60 --path godot -s tests/missions.gd -- first=$((1+k*3)) count=3 > "$O/$k" 2>&1 & p+=($!); done; wait "${p[@]}"
cat "$O"/* | grep -E 'SCRIPT ERROR|res://' | sort | uniq -c | head
cat "$O"/* | node -e '
const L=require("fs").readFileSync(0,"utf8").split("\n"), get=k=>L.filter(l=>l.startsWith(k+" ")).map(l=>JSON.parse(l.slice(k.length+1))), maps=get("MAP"), r=get("MISSION"), n=f=>r.filter(f).length, lanes=["west","main","east"], flat=x=>x.counters.flat()
for(const x of r) console.log(String(x.seed).padStart(3), x.style.padEnd(5), x.won?"won ":"lost", "stage",x.leg, String(x.secs).padStart(4)+" s", "down",String(x.kills).padStart(2)+"/"+String(x.foes).padEnd(2),"hits",x.hits,"by sentry",x.by_gun, x.counters.map(c=>c.join("+")).join(" > "))
let bad=0; const ok=(w,p,g)=>{if(!p)bad++;console.log(p?"ok   ":"FAIL ",w,p?"":JSON.stringify(g))}
ok("40 maps stay passable whichever lanes close",maps.length===40&&maps.every(m=>!m.bad.length),maps.filter(m=>m.bad.length).slice(0,3)); ok("every mission ran",r.length===24,r.length)
const a=r.filter(x=>x.counters.length); ok("the lane used is the lane closed",a.every(x=>!x.counters[0].some(c=>c.startsWith("barrier"))||x.counters[0].includes("barrier"+x.used))&&a.filter(x=>x.counters[0].includes("barrier"+x.used)).length>=a.length*.8,a.map(x=>[x.used,x.counters[0]]))
ok("the network gives at least 6 different answers",new Set(a.map(x=>x.counters[0].join())).size>=6,[...new Set(a.map(x=>x.counters[0].join()))]); ok("every kind of counter appears",["barrier","sentry","close","far","drone"].every(k=>a.some(x=>flat(x).some(c=>c.startsWith(k)))),[...new Set(a.flatMap(flat))])
ok("missions can be won and lost",n(x=>x.won)>=2&&n(x=>x.won)<=18,n(x=>x.won)); const w=r.filter(x=>x.won).map(x=>x.secs).sort((a,b)=>a-b); ok("a win takes this player 2 to 8 minutes",w[0]>=120&&w.at(-1)<=480,w); ok("nobody runs out of time",r.every(x=>x.secs<715)); ok("never more than 14 soldiers at once",Math.max(...r.map(x=>x.most))<=14); ok("the stand-in never gets stuck",r.every(x=>x.freed<3),r.map(x=>x.freed))
console.log("won",n(x=>x.won),"of",r.length,"  wins took",w.join(", "),"s"); console.log(bad?"FAILED "+bad:"ALL PASSED")'; rm -rf "$O"
