# Zombie Felix

A first-person tactical game by Phillip Munt, adapted for Folkford. Enter an occupied town, cut the relay, sabotage the core and make it back alive. The defenders react to the route you take.

## Play locally

Open `godot/project.godot` in Godot 4.8 and press F5. The models, textures and sounds are included. You can also run these commands from the repository root.

```sh
godot --headless --path godot --import
godot --path godot
```

Click to deploy. Use WASD to move, the mouse to look, left click to shoot and right click to aim. If the browser does not capture the mouse, drag or use the arrow keys to look. Press F to interact, H to dress a wound, Tab to check your objective and Esc to pause. The menu lists the remaining controls.

| Key | Mode |
| --- | --- |
| 1 | Mission |
| 2 | Yard patrols |
| 3 | Timed firing range |
| 4 | Street |

The Folkford build runs solo. The original two-player Street experiment is available through the local development server described in [the development notes](UPSTREAM.md).

## Build and test

Install the matching Godot Web export templates for a browser build. Run the following after import.

```sh
godot --headless --path godot --export-pack Web "$PWD/zombie.pck"
for test in rules sightlines hits ragdoll stalls folkford; do
  godot --headless --fixed-fps 60 --path godot -s "tests/$test.gd" || exit 1
done
```

The pack requires the matching Godot runtime. For a standalone browser build, export the Web preset to `dist/web/index.html` and run `node services/dev/server.mjs`. Open [localhost:8060](http://localhost:8060).

## Credits and source

[The supplied source snapshot](https://github.com/mp-lb/folkford-adopted-zombies/tree/5d8c39f60a4186f4f5d3f853c930c40e78b3b5c2) includes the author’s additional sound edits. The public history embeds the Git LFS assets and omits personal email addresses. The Folkford adaptation adds loading and position reports, keyboard aiming, pause controls and headless tests.

Published by permission. All rights reserved except where separate terms apply. See [asset credits](godot/art/LICENSES.csv) and [notices](godot/NOTICES.txt).
