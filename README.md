# Pocket Paws

Meet **Lana Crisco**, a fluffy pixel-art cat who lives on your Mac's desktop. She chases your cursor, purrs when you pet her, naps when you step away and finds plenty to do on her own.

<p align="center"><img src="docs/chase.gif" width="720" alt="Lana chases the cursor across a desktop, pounces, catches it with a heart, and gets the zoomies after three catches in a row"></p>

## Pet her

Click her and she meows, then purrs with her eyes closed. Keep petting and she keeps purring. When it fades, she gives you a slow blink.

<p align="center"><img src="docs/pet.gif" width="720" alt="The cursor clicks Lana. She meows, purrs with hearts, and finishes with a slow blink"></p>

## She keeps herself busy

Leave the cursor alone and she rolls onto her back, plays with yarn, chases her tail, bats at a butterfly, makes biscuits and looks around.

<p align="center"><img src="docs/alone.gif" width="720" alt="Lana rolls over, plays with a ball of yarn, chases her tail, bats at a butterfly, kneads and looks around"></p>

## Naps and tricks

<p align="center">
<img src="docs/sleep.gif" width="420" alt="Lana yawns, curls up and sleeps with floating Zs, then wakes when the cursor moves">
<img src="docs/tricks.gif" width="420" alt="Lana tilts her head when the cursor draws a circle, then climbs a window, perches on top and hops down">
</p>

## Ribbons and bells

Pink, blue or white ribbon, a gold or white bell, or none at all.

<p align="center"><img src="docs/outfits.gif" width="560" alt="Twelve Lanas sitting in a grid, one for each combination of ribbon and bell"></p>

## Get her

You need a Mac with macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`). Download this repository, then run `./build.command` in its folder. It builds `Pocket Paws.app`, signs it for your Mac and runs its tests. Open the app and Lana appears near the bottom of your screen. A paw in the menu bar holds all her controls.

The app works offline. It saves no settings, has no login items and never reads what you type. The animations above were recorded from the app's own code and artwork on a made-up desktop.

## Everything she does


### Tricks, meowing and purring

Right-click the cat or open the paw in the menu bar. Under **Tricks**, you can choose **Groom**, **Tilt Head**, **Zoomies**, **Climb a Window**, **Roll Over**, **Chase Her Tail**, or **Play with Yarn**. She finishes a trick you choose even if you move the cursor.

- Draw a small circle with your cursor in either direction. She'll tip her head and follow you with her eyes.
- Click her or choose **Pet Lana**. She meows, then purrs with a heart. Her eyes stay closed for as long as the purr lasts, and she breathes along with it. As it fades, she gives you a slow blink. Keep petting and she keeps purring. If she stops to do something else, the purr fades out. Choose **Meow** to hear just the meow. Turn off **Sounds** in the paw menu for silence. The app makes every sound itself, without recordings. She stays quiet during automatic activities.
- Leave the pointer still for 42 seconds and she'll wash her paw and wipe her face if she's still awake, then again every two and a half minutes. Moving the cursor interrupts an automatic wash.
- Let her catch the cursor three times in a row, with less than 18 seconds between catches, for a burst of zoomies. She takes a minute to recharge between automatic sprints. You can trigger one anytime from **Tricks**.
- Choose **Climb a Window** to send her up a visible window on her display. Leave space above the window if you'd like her to perch on top. If there's no room, she climbs the side and jumps back. If there's no suitable window, she climbs the screen edge. Your clicks pass through during zoomies and climbs.

During a climb, Pocket Paws uses macOS window IDs, positions, and sizes to find an edge and notice if the window moves or disappears. It never captures screenshots or reads window contents. The window in the animation is an illustration.

### On her own

Leave the cursor still for five seconds and Lana finds something to do. She looks around, tilts her head, stretches, shakes herself, bats at a butterfly, plays with a ball of yarn, chases her tail or rolls onto her back. She fits these in between biscuits, washing and sleep, and doesn't repeat one until she's done a few others.

If you aren't typing, clicking or scrolling either, she may also take a stroll away from the cursor and back, pounce at it again, or burst into zoomies. While you're busy she stays in her spot. The longer the cursor stays still, the longer she rests between ideas.

In **Chase Cursor** and **Follow Along Bottom**, moving the cursor gets her attention right away. If she's on her back, she rolls upright first. When she's parked or wandering, she amuses herself whether or not the cursor moves.

### Accessories

Open **Accessories** in the paw menu to choose a **Pink**, **Blue**, or **White Ribbon**, or **No Ribbon**. Below the ribbons, choose a **Gold Bell**, **White Bell**, or **No Bell**. The bell hangs from any ribbon, or sits in the fur under her chin if she isn't wearing one. It swings as she moves and doesn't make a sound. She starts with the white ribbon and white bell each time you open the app.

### Biscuits and loafing

Leave your cursor still for 10 seconds. Once she's sitting, she'll make biscuits with alternating paws, tuck them underneath, and loaf for 12 seconds. Move the cursor to interrupt the routine and return to her previous activity. She does it again every two and a half minutes while the cursor stays still, even while you're typing.

Choose **Make Biscuits** in the paw menu for the whole routine or **Loaf** to skip straight to tucking her paws in. She'll finish a routine you start from the menu even if you keep moving the cursor. You can still pet her, drag her, or choose a different activity.

### Sleep and wake

She yawns and curls up in place after two minutes without input. A click, scroll, or keystroke postpones bedtime. The first movement of the cursor wakes her, even if you move it onto another display. She resumes her previous activity.

Use **Sleep After** in the paw menu to choose 30 seconds, 1, 2, 5, or 10 minutes, or **Never** for the current session. **Take a Nap** starts a deliberate nap that lets you keep working. Choose **Wake Up** or click her to end that nap.

Pocket Paws uses the cursor position and the time since the last input reported by macOS. It does not read what you type.

### Play

- **Chase Cursor** starts on launch. Hold the cursor still so she can catch it. Pull it away during the pounce to make her miss. Clicks pass through during pursuit, the crouch, the swipe, and her reaction.
- **Eye Tracking** is on by default. She looks at the pointer even when you park her. She uses the cursor position on your Mac and never accesses the camera.
- **Hunting Mode** is on by default. She lowers her shoulders, wiggles her hindquarters and springs toward the cursor. Turn it off in the paw menu to keep chasing with quick swipes.
- When her paw touches the cursor tip, she hugs her paws together and a heart floats up. If she misses, she tilts her head, flicks an ear and looks around. The app never moves your pointer.
- When she's sitting, click her for a heart or drag her to park her. To resume chasing, choose **Chase Cursor** from the paw menu or right-click the cat.
- Right-click her or use the paw in the menu bar to play with a butterfly, pounce, nap, change her size or accessories, or quit.
- **Stay Here** parks her. **Follow Along Bottom** tracks the cursor horizontally. **Return to Screen Bottom** lets her wander on her own.
- The app uses no network, login items, or saved settings.

## Build

Run `./build.command` in this folder on a Mac with the Xcode Command Line Tools. The script builds and locally signs Pocket Paws.app and runs its headless tests. It uses the 3,360 included transparent frames and the two Gaze files. The built app is independent of the source folder.

## Art

To regenerate the art after changing the drawing code, run `python3 draw_pet.py` with Pillow installed, then rebuild the app. The frames have 112 × 88 pixels, 35 poses, eight frames per pose and twelve accessory variants. Running it also makes a Pocket-Paws.png sheet that shows the version with the blue ribbon and gold bell, in the order sit, walk, run, leap, sleep, stretch, play, love, swat, reach, scoop, clasp, hunt, caught, miss, doze, wake, knead, tuck, loaf, rise, groom, tilt, climb, perch, meow, purr, blink, look, shake, yarn, spin, flop, belly and righted. Gaze.png and Gaze.json store the eye patches and their positions for 15 directions.

Her look is based on photos of a real cat. The desktop pet idea came from [Alaa Alaff’s reel](https://www.instagram.com/reel/DgaDT85ogcP/).
