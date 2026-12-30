# Exercise studio

Draws the exercise videos: a man and a woman in a grey anatomy style, with the worked muscles in red. The iOS app doesn't use this folder, only the videos it makes.

- `../exercises`: one file per exercise.
- `src/figure`: the figures, their clothes and the skeleton controls.
- `src/equipment`: dumbbells and the bench.
- `builder`: Python that makes the figures' files. You only need it to change the figures themselves.

## Setup

You need Node 22.12 or later, Google Chrome and ffmpeg (`brew install ffmpeg`).

```sh
cd studio
npm install
npm run models
```

`npm run models` downloads the figures (about 50 MB). They're attached to a GitHub release because they're too big for git.

## Rendering

```sh
npm run render -- hammer-curl             # both figures
npm run render -- hammer-curl woman       # one figure
npm run render -- hammer-curl man 0.75    # one picture, three quarters of the way through the lift
npm run render -- all                     # everything
npm run check                             # type-check
```

Results go in `studio/out`, which isn't in git. Each video is one rep that loops, 1440 × 1800 at 30 frames a second. Next to it is a `-frames.png` strip of six moments, for checking the movement at a glance.

## Adding an exercise

1. Copy the closest file in `exercises/`. The file name is the exercise's ID.
2. Change its `name`, `cue`, `muscles`, `phases` and `camera`. `src/exercise.ts` explains each field.
3. Write `pose(body, t)`, where `t` goes from 0 at the start of the lift to 1 at the other end:
   - `body.hips` moves and tilts the whole body.
   - `body.step` puts an ankle at a point, and the knee and hip follow.
   - `body.swing` points an arm in a direction, and `body.grip` puts a hand on a handle.
   - `body.spin` turns any single joint.
4. Render both figures and look at the frames.

Positions are in metres in the body's own space: x to the figure's left, y towards the head and z out of the chest. Standing, the ankles are at y = -0.746. The figures are different sizes, so measure from the body with `body.at` and `body.rest` where you can.

Check that:

- the whole figure stays in the picture
- the worked muscles are visible and nothing passes in front of the face
- weights don't touch each other, the body or the bench
- feet stay still on the floor, and the last frame leads back into the first
- the movement is right for the exercise

Choose the pose, camera and equipment yourself. Don't copy another company's exercise pictures or videos.

A misspelt muscle or joint stops the render with a list of the names you can use.

## Changing the figures

The figures start from [MakeHuman's](https://github.com/makehumancommunity/makehuman) base body, which is released under CC0. The finished figures are MIT licensed, like the rest of this repo. This rebuilds everything in `models/` in about a minute:

```sh
cd studio/builder
git clone https://github.com/makehumancommunity/makehuman
git -C makehuman checkout a8bc2d54ff0ac92e78ff71431b1023eda42bf482
python3 -m venv cache/venv
cache/venv/bin/pip install -r requirements.txt
cache/venv/bin/python build.py
```

The anatomy drawing is in `muscles.py`, body shapes are in `body.py` and `figures.py`, and hair is in `hair.py`. Clothes and colours are drawn when rendering, so they don't need a rebuild: see `src/figure/garments.ts` and `src/figure/style.ts`.

To share a change, run `npm run models:pack -- 2` with the next version number, attach the file it makes to a new GitHub release, and commit `models.json`.
