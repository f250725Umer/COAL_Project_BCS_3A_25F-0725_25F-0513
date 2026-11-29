# Super Hardhat Engine

EL2003 Computer Organization and Assembly Language - Semester Project (Super Mario Engine)

A Mario style platformer written in 8086 assembly (NASM), running as a .COM program in DOSBox.

## Team

| Name | Roll No | Work |
|---|---|---|
| Umer Hameed | 25F-0725 | Modules 1 to 15 (all code), GitHub repo, build and memory setup |
| Ali Hassan | 25F-0513 | Testing of Section 7.7, screenshots, README (controls, debug keys, game states), report |

## Files

| File | What it is |
|---|---|
| `mario.asm` | Complete source in one file (assemble this) |
| `MARIO.COM` | Assembled program |
| `src/` | The same source split in 5 parts for easy reading: data, graphics, interrupts, game logic, states and main loop |

## Build

```
nasm mario.asm -o MARIO.COM
```
Works with NASM 0.98 (DOS) and NASM 2.x. The source starts with `cpu 8086`, so only 8086 instructions are accepted.

## Run (DOSBox)

```
mount c d:\ASSEMBLY
c:
mario
```
Press Ctrl+F12 a few times (about 20000 cycles or more) before starting, otherwise the game runs slowly.

## Controls

| Key | Action |
|---|---|
| Left / Right arrows | Walk |
| Left Shift (hold) | Run |
| Space | Jump (hold for a higher jump) |
| P | Pause / resume |
| Esc | Back to title (on the title screen: exit to DOS) |
| Up / Down, Enter | Choose and select on the title menu |

## Debug keys

Only for the viva tests 11 and 13:

| Key | Effect |
|---|---|
| T | Time left becomes 5 seconds |
| C | Coins become 99 (the next coin gives 1 life) |

## Memory choices

- The program first shrinks its own memory block to 64 KB with DOS function 4Ah (BX = 1000h paragraphs).
- The frame buffer is a separate 64000 byte block (BX = 0FA0h paragraphs) taken from DOS with function 48h. If DOS cannot give it, the program prints a message and exits.
- Every frame is drawn into the buffer, then copied to video memory (segment 0A000h) with one `REP MOVSW` of 32000 words after waiting for the vertical retrace (port 3DAh).
- The buffer is returned to DOS with function 49h before exit.

## Interrupts

- **Keyboard (int 09h):** own handler reads the scan code from port 60h and keeps two tables: `keys` (held) and `hits` (pressed once).
- **Timer (int 08h):** the PIT is set to 30 ticks per second (divisor 39773). The old DOS handler is still called about 18.2 times per second so the DOS clock stays correct.
- Both old vectors are saved (int 21h, 35h) and restored (int 21h, 25h) on exit, and the PIT is set back to normal.

## Game states

The main loop calls one procedure per frame through a jump table (`state_table`), chosen by `game_state`:

0. **Title**: game name, START GAME / EXIT menu, team names.
1. **Playing**: input, physics, enemies, collisions, items, camera, clock, then drawing.
2. **Paused**: the world is drawn but nothing moves; P resumes, Esc goes to the title.
3. **Dying**: Mario hops up (no hop in a pit) and falls for about 1.5 seconds, then one life is lost.
4. **Life lost**: black screen with WORLD 1-1 and the lives left for 2 seconds, then the level restarts.
5. **Win sequence**: flag points by height, Mario slides down the pole, then hides for 1 second.
6. **Level complete**: time left x 50 bonus and final score; Enter returns to the title.
7. **Game over**: final score; Enter returns to the title.

## Deviations from the manual

- Pages A.2, A.3 and A.5 of Appendix A were missing from our copy, so the physics numbers were chosen by us (listed at the top of `mario.asm`).
- Game name is "Super Hardhat Engine"; the level layout is our own design.
- The second Koopa starts before the second pit (x = 672) so a kicked shell can reach the Goombas.
- After the flag, Mario hides for 1 second instead of walking into a castle.
- Invulnerability after a hit lasts 60 frames (2 seconds).

## Testing

All 17 tests of Section 7.7 were run in DOSBox 0.74-3 and passed. Screenshots of each test are in the main folder of the repository, named by test number (01 to 16).

## Known limitations

- Only one level (World 1-1).
- No sound.
- Hitting a block from below does not kill an enemy standing on it.
- A shell never turns back into a Koopa.
- At low DOSBox speed (3000 cycles) the game runs slowly.
