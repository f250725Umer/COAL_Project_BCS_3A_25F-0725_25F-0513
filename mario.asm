;super hardhat engine - EL2003 COAL semester project (super mario engine)
;build: nasm -f bin mario.asm -o MARIO.COM
;run in dosbox (set cycles=max for a smooth 30 frames per second)
;
;modules
; 1 skeleton, variables, clean exit       9 player physics (8.8 fixed point)
; 2 mode 13h, fillrect, putpixel          10 tile and entity collision
; 3 level map, tiles, gettile, resetmap   11 enemies and shells
; 4 sprites, drawsprite                   12 blocks, coins, mushroom
; 5 frame buffer (dos memory)             13 score, health, lives, hud
; 6 camera and scrolling                  14 game states, screens, menus
; 7 keyboard interrupt (int 09h)          15 win, lose, restart, clean exit
; 8 timer interrupt (int 08h), clock
;
;numbers used in the game (for reference)
;screen: 320 x 200, video segment 0xA000, mode 13h, text mode 03h
;tile: 16 x 16, map: 60 x 12 tiles = 720 bytes, level width 960 px
;camera: max 640 (960 - 320), follows mario after screen x 160
;map rows: row 0 = hud, rows 10 and 11 = ground, mario stands on row 9
;tile codes: 0 sky, 1 ground, 2 brick, 3 question (coin), 4 question (mushroom),
;            5 used block, 6 pipe, 7 stair, 8 coin, 9 pole, 10 flag top
;solid tiles: 1 to 7
;scan codes: esc 01h, p 19h, enter 1Ch, left shift 2Ah, space 39h,
;            up 48h, left 4Bh, right 4Dh, down 50h
;timer: pit set to 30 ticks per second (divisor 39773 = 9B5Dh),
;       the old dos timer is still called 18.2 times per second
;physics (8.8 fixed point, 30 fps): accel 0018h, friction 0010h, brake 0030h,
;        max walk 0180h, max run 0280h, gravity 0060h, jump 06C0h,
;        jump cut 0300h, max fall 0700h
;positions: x and y are whole pixels (word) plus a fraction byte
;form: 0 small (16 x 16), 1 super (16 x 32)
;states: 0 title, 1 playing, 2 paused, 3 dying, 4 life lost,
;        5 win sequence, 6 level complete, 7 game over
;enemy / item record (16 bytes):
;   +0 type, +1 state, +2 x, +4 y, +6 vx, +8 vy, +10 x fraction,
;   +11 y fraction, +12 timer, +14 grace frames, +15 on ground
;enemy types: 1 grub (goomba rules), 2 turtle (koopa rules)
;enemy states: 0 waiting, 1 walking, 2 flat, 4 shell still, 5 shell sliding
;item types: 1 mushroom, 2 coin popping out of a block

cpu 8086
org 0x0100
jmp start

;----------------------------------------
;variables
;----------------------------------------

;hero
hero_x: dw 32
hero_xf: db 0
hero_y: dw 144
hero_yf: db 0
hero_vx: dw 0
hero_vy: dw 0
hero_prev_y: dw 144
on_ground: db 1
facing: db 0
form: db 0
hp: db 1
invuln_timer: dw 0
stomp_chain: dw 0
hero_hidden: db 0
death_pit: db 0
flag_hit: db 0

;enemies (8 records x 16 bytes) and their start positions
enemies: times 128 db 0
enemy_start:
db 1,0
dw 192,144,0xFF80,0
db 0,0
dw 0
db 0,0
db 1,0
dw 320,144,0xFF80,0
db 0,0
dw 0
db 0,0
db 2,0
dw 416,144,0xFF40,0
db 0,0
dw 0
db 0,0
db 1,0
dw 576,144,0xFF80,0
db 0,0
dw 0
db 0,0
db 1,0
dw 624,144,0xFF80,0
db 0,0
dw 0
db 0,0
db 2,0
dw 672,144,0xFF40,0
db 0,0
dw 0
db 0,0
times 32 db 0

;items: mushrooms and popping coins (4 records x 16 bytes)
items: times 64 db 0

;score
score_lo: dw 0
score_hi: dw 0
coins: dw 0
lives: dw 3
time_bonus: dw 0
chain_points: dw 100,200,400,500,800,1000,2000,4000,5000,8000

;clock
tick_count: dw 0
last_tick: dw 0
elapsed: dw 0
pit_acc: dw 0
time_left: dw 300
sec_ticks: dw 0
frame_count: dw 0

;keys: held (1 = held) and hit (set when pressed, cleared by the game)
keys: times 128 db 0
hits: times 128 db 0

;camera and state
camera_x: dw 0
game_state: dw 0
state_timer: dw 0
menu_sel: dw 0
quit_flag: db 0
state_table: dw st_title,st_playing,st_paused,st_dying,st_lifelost,st_winseq,st_levelcomplete,st_gameover

;saved interrupt vectors
old_kb_off: dw 0
old_kb_seg: dw 0
old_timer_off: dw 0
old_timer_seg: dw 0

;drawing target segment: 0xA000 = screen, or the frame buffer segment
draw_seg: dw 0xA000
buffer_seg: dw 0

;bios 8 x 8 font
font_off: dw 0
font_seg: dw 0

;text (0 = end)
nomem_msg: db 'Not enough memory for the frame buffer$'
str_name: db 'SUPER HARDHAT ENGINE',0
str_start: db 'START GAME',0
str_exit: db 'EXIT',0
str_arrow: db '>',0
str_team1: db 'TEAM: Umer Hameed [25F-0725]',0
str_team2: db '      Ali Hassan  [25F-0513]',0
str_keys: db 'ARROWS MOVE  SHIFT RUN  SPACE JUMP',0
str_score: db 'SCORE',0
str_coins: db 'COINS',0
str_world: db 'WORLD',0
str_time: db 'TIME',0
str_lives: db 'LIVES',0
str_hp: db 'HP',0
str_11: db '1-1',0
str_x: db 'x',0
str_world11: db 'WORLD 1-1',0
str_paused: db 'PAUSED',0
str_pausekeys: db 'P RESUME   ESC TITLE',0
str_gameover: db 'GAME OVER',0
str_enter: db 'PRESS ENTER',0
str_complete: db 'LEVEL COMPLETE',0
str_timeleft: db 'TIME LEFT',0
str_x50: db 'x 50 =',0
str_final: db 'FINAL SCORE',0

;colour of each tile code 0 to 10
tile_colours: db 9,6,4,14,14,8,2,7,9,9,9

;level map (60 x 12), never changed
original_map:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ;row 0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0   ;row 1
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,10,0,0   ;row 2
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,8,8,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,9,0,0   ;row 3
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,9,0,0   ;row 4
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,9,0,0   ;row 5
db 0,0,0,0,0,4,0,0,2,3,2,3,2,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,2,2,4,2,2,0,0,0,3,0,0,0,0,0,0,0,0,0,0,0,7,0,0,0,9,0,0   ;row 6
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,8,8,0,8,8,0,0,0,6,6,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,8,0,0,0,0,0,0,7,7,0,0,0,9,0,0   ;row 7
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6,6,0,0,0,0,0,0,0,0,0,0,0,6,6,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,7,7,7,0,0,0,9,0,0   ;row 8
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,6,6,0,0,0,0,0,0,0,0,0,0,0,6,6,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,7,7,7,7,0,0,0,7,0,0   ;row 9
db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1   ;row 10
db 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1   ;row 11

;working copy of the map (changed when blocks are hit and coins taken)
working_map: times 720 db 0

;sprites: 16 bytes per row, colour 0 = transparent
;16 x 16: hero (small), grub, turtle, shell, mushroom, coin
;16 x 32: hero (big)
spr_hero_stand:
db 0,0,0,0,0,0,14,14,14,14,0,0,0,0,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,0,0,0
db 0,0,0,6,6,6,6,6,6,6,6,6,6,6,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,16,16,66,0,0,0,0
db 0,0,0,0,0,0,66,66,66,66,0,0,0,0,0,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,0,42,42,42,42,42,42,42,42,42,42,0,0,0
db 0,0,66,42,42,42,42,42,42,42,42,42,42,66,0,0
db 0,0,66,0,3,3,3,3,3,3,3,3,0,66,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,0,0,3,3,3,0,0,0,0
db 0,0,0,0,6,6,6,0,0,6,6,6,0,0,0,0
db 0,0,0,6,6,6,6,0,0,6,6,6,6,0,0,0

spr_hero_run:
db 0,0,0,0,0,0,14,14,14,14,0,0,0,0,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,0,0,0
db 0,0,0,6,6,6,6,6,6,6,6,6,6,6,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,16,16,66,0,0,0,0
db 0,0,0,0,0,0,66,66,66,66,0,0,0,0,0,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,0,42,42,42,42,42,42,42,42,42,42,66,0,0
db 0,0,66,42,42,42,42,42,42,42,42,42,42,0,0,0
db 0,0,66,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,3,3,3,3,3,3,3,3,3,3,0,0,0
db 0,0,3,3,3,0,0,0,0,0,0,3,3,3,0,0
db 0,6,6,6,0,0,0,0,0,0,0,0,6,6,6,0
db 0,6,6,0,0,0,0,0,0,0,0,0,0,6,6,0

spr_hero_jump:
db 0,0,0,0,0,0,14,14,14,14,0,0,0,66,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,66,0,0
db 0,0,0,6,6,6,6,6,6,6,6,6,6,6,66,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,42,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,42,42,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,66,42,0,0
db 0,0,0,0,0,66,66,66,66,16,16,66,42,0,0,0
db 0,0,0,0,0,0,66,66,66,66,42,42,0,0,0,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,0,42,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,66,42,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,66,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,3,3,0,0
db 0,0,0,0,3,3,3,0,0,0,0,3,3,6,6,0
db 0,0,0,6,6,6,6,0,0,0,0,0,6,6,6,0
db 0,0,0,6,6,6,0,0,0,0,0,0,0,0,0,0

spr_big_stand:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,14,14,14,14,0,0,0,0,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,0,0,0
db 0,0,0,6,6,6,6,6,6,6,6,6,6,6,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,16,16,66,0,0,0,0
db 0,0,0,0,0,0,66,66,66,66,66,0,0,0,0,0
db 0,0,0,0,0,0,0,66,66,66,0,0,0,0,0,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,0,42,42,42,42,42,42,42,42,42,42,0,0,0
db 0,0,42,42,42,42,42,42,42,42,42,42,42,42,0,0
db 0,0,42,42,42,42,15,42,42,42,15,42,42,42,0,0
db 0,0,42,42,42,42,42,42,42,42,42,42,42,42,0,0
db 0,66,66,42,42,42,42,42,42,42,42,42,42,66,66,0
db 0,66,66,0,42,42,42,42,42,42,42,42,0,66,66,0
db 0,66,66,0,3,3,3,3,3,3,3,3,0,66,66,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,0,3,3,3,3,0,0,0
db 0,0,0,0,3,3,3,0,0,0,3,3,3,0,0,0
db 0,0,0,0,3,3,3,0,0,0,3,3,3,0,0,0
db 0,0,0,0,3,3,3,0,0,0,3,3,3,0,0,0
db 0,0,0,6,6,6,6,0,0,0,6,6,6,6,0,0
db 0,0,6,6,6,6,6,0,0,0,6,6,6,6,6,0

spr_big_run:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,14,14,14,14,0,0,0,0,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,0,0,0
db 0,0,0,6,6,6,6,6,6,6,6,6,6,6,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,16,16,66,0,0,0,0
db 0,0,0,0,0,0,66,66,66,66,66,0,0,0,0,0
db 0,0,0,0,0,0,0,66,66,66,0,0,0,0,0,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,0,42,42,42,42,42,42,42,42,42,42,0,0,0
db 0,0,42,42,42,42,42,42,42,42,42,42,42,42,0,0
db 0,0,42,42,42,42,15,42,42,42,15,42,42,42,0,0
db 0,0,42,42,42,42,42,42,42,42,42,42,42,42,0,0
db 0,66,66,42,42,42,42,42,42,42,42,42,42,66,66,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,66,66,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,66,66,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,3,3,3,3,3,3,3,3,3,3,0,0,0
db 0,0,0,3,3,3,3,0,0,3,3,3,3,0,0,0
db 0,0,3,3,3,3,0,0,0,0,3,3,3,3,0,0
db 0,0,3,3,3,0,0,0,0,0,0,3,3,3,0,0
db 0,3,3,3,0,0,0,0,0,0,0,0,3,3,3,0
db 0,3,3,3,0,0,0,0,0,0,0,0,3,3,3,0
db 0,6,6,6,0,0,0,0,0,0,0,0,6,6,6,0
db 6,6,6,6,0,0,0,0,0,0,0,0,6,6,6,6
db 6,6,6,0,0,0,0,0,0,0,0,0,0,6,6,6
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

spr_big_jump:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,14,14,14,14,0,0,0,0,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,0,0,0
db 0,0,0,6,6,6,6,6,6,6,6,6,6,6,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,16,66,66,16,0,0,0,0
db 0,0,0,0,66,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,66,66,66,66,0,0,0
db 0,0,0,0,0,66,66,66,66,16,16,66,0,0,0,0
db 0,0,0,0,0,0,66,66,66,66,66,0,0,0,0,0
db 0,0,0,0,0,0,0,66,66,66,0,0,0,0,0,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,0,42,42,42,42,42,42,42,42,42,42,0,0,0
db 0,0,42,42,42,42,42,42,42,42,42,42,42,42,66,66
db 0,0,42,42,42,42,15,42,42,42,15,42,42,42,66,66
db 0,0,42,42,42,42,42,42,42,42,42,42,42,42,0,0
db 0,66,66,42,42,42,42,42,42,42,42,42,42,0,0,0
db 0,66,66,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,66,66,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,0,0,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,3,3,0,0
db 0,0,0,0,3,3,3,3,3,3,3,3,3,3,3,0
db 0,0,0,0,3,3,3,3,0,0,0,3,3,3,6,6
db 0,0,0,0,3,3,3,0,0,0,0,0,6,6,6,0
db 0,0,0,0,3,3,3,0,0,0,0,0,0,0,0,0
db 0,0,0,0,3,3,3,0,0,0,0,0,0,0,0,0
db 0,0,0,0,3,3,3,0,0,0,0,0,0,0,0,0
db 0,0,0,6,6,6,6,0,0,0,0,0,0,0,0,0
db 0,0,6,6,6,6,6,0,0,0,0,0,0,0,0,0

spr_grub_walk:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,5,5,5,5,5,5,0,0,0,0,0
db 0,0,0,5,5,5,5,5,5,5,5,5,5,0,0,0
db 0,0,5,5,13,13,5,5,5,5,13,13,5,5,0,0
db 0,0,5,5,15,15,16,5,5,15,15,16,5,5,0,0
db 0,5,5,5,15,15,16,5,5,15,15,16,5,5,5,0
db 0,5,5,5,5,5,5,5,5,5,5,5,5,5,5,0
db 0,5,5,5,5,16,16,16,16,16,16,5,5,5,5,0
db 0,5,5,5,5,5,5,5,5,5,5,5,5,5,5,0
db 0,0,5,5,5,5,5,5,5,5,5,5,5,5,0,0
db 0,0,0,5,5,5,5,5,5,5,5,5,5,0,0,0
db 0,0,0,16,16,0,0,0,0,0,0,16,16,0,0,0
db 0,0,16,16,16,0,0,0,0,0,0,16,16,16,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

spr_grub_flat:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,5,5,5,5,5,5,5,5,0,0,0,0
db 0,5,5,15,16,5,5,5,5,5,5,15,16,5,5,0
db 5,5,5,5,5,5,5,5,5,5,5,5,5,5,5,5
db 0,16,16,0,0,0,0,0,0,0,0,0,0,16,16,0

spr_turtle:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,2,2,2,2,2,2,0,0,0,0,0
db 0,0,0,2,2,10,2,2,2,2,10,2,2,0,0,0
db 0,0,2,2,10,10,10,2,2,10,10,10,2,2,0,0
db 0,0,2,10,10,10,2,2,2,2,10,10,10,2,0,0
db 0,2,2,2,2,2,2,2,2,2,2,2,2,2,10,10
db 0,15,15,15,15,15,15,15,15,15,15,15,15,15,10,16
db 0,0,10,10,0,0,0,0,0,0,10,10,10,10,10,10
db 0,0,10,10,0,0,0,0,0,0,10,10,0,0,0,0
db 0,10,10,10,0,0,0,0,0,10,10,10,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

spr_shell:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,2,2,2,2,2,2,0,0,0,0,0
db 0,0,0,2,2,10,2,2,2,2,10,2,2,0,0,0
db 0,0,2,2,10,10,10,2,2,10,10,10,2,2,0,0
db 0,0,2,10,10,10,2,2,2,2,10,10,10,2,0,0
db 0,2,2,2,2,2,2,2,2,2,2,2,2,2,2,0
db 0,15,15,15,15,15,15,15,15,15,15,15,15,15,15,0
db 0,0,15,15,15,15,15,15,15,15,15,15,15,15,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

spr_mushroom:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,42,42,42,42,0,0,0,0,0,0
db 0,0,0,0,42,42,42,42,42,42,42,42,0,0,0,0
db 0,0,0,42,42,14,14,42,42,42,42,14,42,42,0,0
db 0,0,42,42,14,14,14,42,42,42,42,42,42,42,42,0
db 0,0,42,42,42,42,42,42,42,14,14,42,42,42,42,0
db 0,42,42,42,42,42,42,42,14,14,14,14,42,42,42,0
db 0,42,42,42,42,42,42,42,42,42,42,42,42,42,42,0
db 0,0,7,7,7,7,7,7,7,7,7,7,7,7,0,0
db 0,0,0,0,0,15,15,15,15,15,15,0,0,0,0,0
db 0,0,0,0,0,15,15,15,15,15,15,0,0,0,0,0
db 0,0,0,0,0,15,15,15,15,15,15,0,0,0,0,0
db 0,0,0,0,0,15,15,15,15,15,15,0,0,0,0,0
db 0,0,0,0,15,15,15,15,15,15,15,15,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0

spr_coin:
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,14,14,14,14,14,14,0,0,0,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,0,0,0
db 0,0,0,14,14,14,6,6,6,6,14,14,14,0,0,0
db 0,0,0,14,14,6,14,14,14,14,6,14,14,0,0,0
db 0,0,0,14,14,6,14,14,14,14,6,14,14,0,0,0
db 0,0,0,14,14,6,14,14,14,14,6,14,14,0,0,0
db 0,0,0,14,14,6,14,14,14,14,6,14,14,0,0,0
db 0,0,0,14,14,6,14,14,14,14,6,14,14,0,0,0
db 0,0,0,14,14,6,14,14,14,14,6,14,14,0,0,0
db 0,0,0,14,14,14,6,6,6,6,14,14,14,0,0,0
db 0,0,0,0,14,14,14,14,14,14,14,14,0,0,0,0
db 0,0,0,0,0,14,14,14,14,14,14,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
db 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0


;========================================
;graphics (modules 2 to 6)
;========================================

;textmode
;purpose: switch back to 80x25 text mode
;inputs: none
;outputs: none
;registers changed: none
textmode:
push ax
mov ax,0x0003
int 0x10
pop ax
ret

;gfxmode
;purpose: switch to vga mode 13h (320 x 200, 256 colours)
;inputs: none
;outputs: none
;registers changed: none
gfxmode:
push ax
mov ax,0x0013
int 0x10
pop ax
ret

;getfont
;purpose: get the address of the bios 8 x 8 font (int 10h, ax = 1130h)
;inputs: none
;outputs: font_off, font_seg
;registers changed: none
getfont:
push ax
push bx
push cx
push dx
push es
push bp
mov ax,0x1130
mov bh,0x03
int 0x10
mov [font_off],bp
mov [font_seg],es
pop bp
pop es
pop dx
pop cx
pop bx
pop ax
ret

;fillrect
;purpose: fill a rectangle with one colour, clipped to the screen
;inputs (stack, pushed in this order): x, y, w, h, colour
;outputs: none
;registers changed: none
fillrect:
push bp
mov bp,sp
push ax
push bx
push cx
push dx
push si
push di
push es
mov ax,[bp+12]
mov bx,[bp+10]
mov cx,[bp+8]
mov dx,[bp+6]
cmp ax,0
jge fillrect_xok
add cx,ax
mov ax,0
fillrect_xok:
cmp bx,0
jge fillrect_yok
add dx,bx
mov bx,0
fillrect_yok:
mov si,ax
add si,cx
cmp si,320
jle fillrect_rok
mov cx,320
sub cx,ax
fillrect_rok:
mov si,bx
add si,dx
cmp si,200
jle fillrect_bok
mov dx,200
sub dx,bx
fillrect_bok:
cmp cx,0
jle fillrect_done
cmp dx,0
jle fillrect_done
mov di,bx
push cx
mov cl,8
shl di,cl
mov cl,6
shl bx,cl
pop cx
add di,bx
add di,ax
mov es,[draw_seg]
mov al,[bp+4]
cld
fillrect_row:
push di
push cx
rep stosb
pop cx
pop di
add di,320
dec dx
jnz fillrect_row
fillrect_done:
pop es
pop di
pop si
pop dx
pop cx
pop bx
pop ax
pop bp
ret 10

;drawbox
;purpose: a filled box with a 2 pixel border
;inputs (stack, pushed in this order): x, y, w, h, fill colour, border colour
;outputs: none
;registers changed: none
drawbox:
push bp
mov bp,sp
push ax
push word [bp+14]
push word [bp+12]
push word [bp+10]
push word [bp+8]
push word [bp+4]
call fillrect
mov ax,[bp+14]
add ax,2
push ax
mov ax,[bp+12]
add ax,2
push ax
mov ax,[bp+10]
sub ax,4
push ax
mov ax,[bp+8]
sub ax,4
push ax
push word [bp+6]
call fillrect
pop ax
pop bp
ret 12

;drawtile
;purpose: draw one 16 x 16 tile at a screen position (clipped)
;inputs (stack, pushed in this order): x, y, tile code
;outputs: none
;registers changed: none
drawtile:
push bp
mov bp,sp
push ax
push bx
mov bx,[bp+4]
mov al,[tile_colours+bx]
mov ah,0
push word [bp+8]
push word [bp+6]
mov bx,16
push bx
push bx
push ax
call fillrect
mov bx,[bp+4]
cmp bx,2
je drawtile_brick
cmp bx,3
je drawtile_question
cmp bx,4
je drawtile_question
cmp bx,8
je drawtile_coin
cmp bx,9
jne drawtile_pole_skip1
jmp drawtile_pole
drawtile_pole_skip1:
cmp bx,10
je drawtile_flag
jmp drawtile_done
drawtile_brick:
push word [bp+8]
mov ax,[bp+6]
add ax,7
push ax
mov ax,16
push ax
mov ax,1
push ax
mov ax,16
push ax
call fillrect
mov ax,[bp+8]
add ax,7
push ax
push word [bp+6]
mov ax,1
push ax
mov ax,7
push ax
mov ax,16
push ax
call fillrect
jmp drawtile_done
drawtile_question:
mov ax,[bp+8]
add ax,6
push ax
mov ax,[bp+6]
add ax,4
push ax
mov ax,4
push ax
mov ax,8
push ax
mov ax,6
push ax
call fillrect
jmp drawtile_done
drawtile_coin:
mov ax,[bp+8]
add ax,4
push ax
mov ax,[bp+6]
add ax,4
push ax
mov ax,8
push ax
push ax
mov ax,14
push ax
call fillrect
jmp drawtile_done
drawtile_flag:
mov ax,[bp+8]
inc ax
push ax
mov ax,[bp+6]
add ax,2
push ax
mov ax,6
push ax
push ax
mov ax,2
push ax
call fillrect
drawtile_pole:
mov ax,[bp+8]
add ax,7
push ax
push word [bp+6]
mov ax,2
push ax
mov ax,16
push ax
mov ax,15
push ax
call fillrect
drawtile_done:
pop bx
pop ax
pop bp
ret 6

;drawmap
;purpose: draw the visible part of the working map for a camera position
;         (21 columns, first column = camera / 16, shifted by camera mod 16)
;         sky tiles are skipped because the buffer is cleared to sky first
;inputs (stack): camera x
;outputs: none
;registers changed: none
drawmap:
push bp
mov bp,sp
sub sp,4
push ax
push bx
push cx
push dx
push si
push di
mov ax,[bp+4]
mov si,ax
mov cl,4
shr si,cl
mov [bp-2],si
and ax,15
mov di,0
sub di,ax
mov [bp-4],di
mov bx,60
mov dx,16
drawmap_row:
mov si,[bp-2]
mov di,[bp-4]
mov cx,21
drawmap_col:
cmp si,60
jae drawmap_rowdone
mov al,[working_map+bx+si]
cmp al,0
je drawmap_next
mov ah,0
push di
push dx
push ax
call drawtile
drawmap_next:
inc si
add di,16
loop drawmap_col
drawmap_rowdone:
add bx,60
add dx,16
cmp dx,192
jne drawmap_row
pop di
pop si
pop dx
pop cx
pop bx
pop ax
mov sp,bp
pop bp
ret 2

;drawsprite
;purpose: draw a 16-wide sprite, colour 0 is transparent, clipped at every edge
;inputs (stack, pushed in this order): x, y, sprite address, flags
;        flags: bit 0 = mirror, bit 1 = tall (32 rows), bit 2 = half-transparent
;outputs: none
;registers changed: none
drawsprite:
push bp
mov bp,sp
sub sp,4
push ax
push bx
push cx
push dx
push si
push di
push es
mov es,[draw_seg]
mov word [bp-2],16
test word [bp+4],2
jz drawsprite_start
mov word [bp-2],32
drawsprite_start:
mov bx,[bp+6]
mov word [bp-4],0
drawsprite_row:
mov ax,[bp+8]
add ax,[bp-4]
cmp ax,200
jae drawsprite_nextrow
mov dx,ax
mov cl,8
shl dx,cl
mov cl,6
shl ax,cl
add dx,ax
mov cx,0
drawsprite_col:
mov si,cx
test word [bp+4],1
jz drawsprite_get
mov si,15
sub si,cx
drawsprite_get:
mov al,[bx+si]
cmp al,0
je drawsprite_nextcol
test word [bp+4],4
jz drawsprite_put
mov di,[bp-4]
add di,cx
test di,1
jnz drawsprite_nextcol
drawsprite_put:
mov di,[bp+10]
add di,cx
cmp di,320
jae drawsprite_nextcol
add di,dx
mov [es:di],al
drawsprite_nextcol:
inc cx
cmp cx,16
jne drawsprite_col
drawsprite_nextrow:
add bx,16
inc word [bp-4]
mov ax,[bp-4]
cmp ax,[bp-2]
jne drawsprite_row
pop es
pop di
pop si
pop dx
pop cx
pop bx
pop ax
mov sp,bp
pop bp
ret 8

;drawentity
;purpose: draw a sprite at a world position (subtracts camera_x),
;         only when -16 < screen x < 320
;inputs (stack, pushed in this order): world x, y, sprite address, flags
;outputs: none
;registers changed: none
drawentity:
push bp
mov bp,sp
push ax
mov ax,[bp+10]
sub ax,[camera_x]
cmp ax,-16
jle drawentity_done
cmp ax,320
jge drawentity_done
push ax
push word [bp+8]
push word [bp+6]
push word [bp+4]
call drawsprite
drawentity_done:
pop ax
pop bp
ret 8

;drawchar
;purpose: draw one character of the bios 8 x 8 font (must lie on the screen)
;inputs (stack, pushed in this order): x, y, character, colour
;outputs: none
;registers changed: none
drawchar:
push bp
mov bp,sp
push ax
push bx
push cx
push dx
push si
push di
push ds
push es
mov es,[draw_seg]
mov si,[bp+6]
mov cl,3
shl si,cl
add si,[font_off]
mov di,[bp+8]
mov bx,di
mov cl,8
shl di,cl
mov cl,6
shl bx,cl
add di,bx
add di,[bp+10]
mov ds,[font_seg]
mov dx,8
drawchar_row:
mov al,[si]
inc si
mov ah,[bp+4]
mov cx,8
push di
drawchar_bit:
shl al,1
jnc drawchar_skip
mov [es:di],ah
drawchar_skip:
inc di
loop drawchar_bit
pop di
add di,320
dec dx
jnz drawchar_row
pop es
pop ds
pop di
pop si
pop dx
pop cx
pop bx
pop ax
pop bp
ret 8

;drawtext
;purpose: draw a 0-terminated string
;inputs (stack, pushed in this order): x, y, string address, colour
;outputs: none
;registers changed: none
drawtext:
push bp
mov bp,sp
push ax
push bx
push dx
mov bx,[bp+6]
mov dx,[bp+10]
drawtext_loop:
mov al,[bx]
cmp al,0
je drawtext_done
mov ah,0
push dx
push word [bp+8]
push ax
push word [bp+4]
call drawchar
add dx,8
inc bx
jmp drawtext_loop
drawtext_done:
pop dx
pop bx
pop ax
pop bp
ret 8

;drawnumber
;purpose: draw a 32-bit number as decimal digits with leading zeros,
;         by repeated division by 10 (remainders pushed, popped in reverse)
;inputs (stack, pushed in this order): x, y, low word, high word, digits, colour
;outputs: none
;registers changed: none
drawnumber:
push bp
mov bp,sp
push ax
push bx
push cx
push dx
push si
push di
mov ax,[bp+10]
mov dx,[bp+8]
mov cx,[bp+6]
mov bx,10
drawnumber_div:
push ax
mov ax,dx
mov dx,0
div bx
mov si,ax
pop ax
div bx
push dx
mov dx,si
loop drawnumber_div
mov cx,[bp+6]
mov di,[bp+14]
drawnumber_print:
pop ax
add ax,'0'
push di
push word [bp+12]
push ax
push word [bp+4]
call drawchar
add di,8
loop drawnumber_print
pop di
pop si
pop dx
pop cx
pop bx
pop ax
pop bp
ret 12

;========================================
;frame buffer (module 5)
;========================================

;allocbuffer
;purpose: shrink the program to 64 kb, then ask dos for 64000 bytes
;         (4000 paragraphs) as the frame buffer, and draw into it from now on
;inputs: none
;outputs: cf = 1 if dos could not give the memory
;registers changed: flags
allocbuffer:
push ax
push bx
push es
push cs
pop es
mov ah,0x4A
mov bx,0x1000
int 0x21
jc allocbuffer_done
mov ah,0x48
mov bx,0x0FA0
int 0x21
jc allocbuffer_done
mov [buffer_seg],ax
mov [draw_seg],ax
allocbuffer_done:
pop es
pop bx
pop ax
ret

;freebuffer
;purpose: give the frame buffer back to dos, draw on the screen again
;inputs: none
;outputs: none
;registers changed: none
freebuffer:
push ax
push es
mov ax,[buffer_seg]
cmp ax,0
je freebuffer_done
mov es,ax
mov ah,0x49
int 0x21
mov word [buffer_seg],0
mov word [draw_seg],0xA000
freebuffer_done:
pop es
pop ax
ret

;clearbuffer
;purpose: fill the whole drawing target with one colour (rep stosw)
;inputs (stack): colour
;outputs: none
;registers changed: none
clearbuffer:
push bp
mov bp,sp
push ax
push cx
push di
push es
mov es,[draw_seg]
mov di,0
mov al,[bp+4]
mov ah,al
mov cx,32000
cld
rep stosw
pop es
pop di
pop cx
pop ax
pop bp
ret 2

;showbuffer
;purpose: copy the frame buffer to the screen in one block move (rep movsw)
;inputs: none
;outputs: none
;registers changed: none
showbuffer:
push ax
push cx
push si
push di
push ds
push es
mov ax,[buffer_seg]
cmp ax,0
je showbuffer_done
mov ds,ax
mov ax,0xA000
mov es,ax
mov si,0
mov di,0
mov cx,32000
cld
rep movsw
showbuffer_done:
pop es
pop ds
pop di
pop si
pop cx
pop ax
ret

;========================================
;interrupts (modules 7 and 8)
;========================================

;hookints
;purpose: save the old int 08h / 09h vectors, install our own handlers,
;         and set the pit to 30 ticks per second
;inputs: none
;outputs: none
;registers changed: none
hookints:
push ax
push bx
push dx
push es
mov ax,0x3509
int 0x21
mov [old_kb_off],bx
mov [old_kb_seg],es
mov ax,0x3508
int 0x21
mov [old_timer_off],bx
mov [old_timer_seg],es
cli
mov ax,0x2509
mov dx,kbisr
int 0x21
mov ax,0x2508
mov dx,timerisr
int 0x21
mov al,0x36
out 0x43,al
mov al,0x5D
out 0x40,al
mov al,0x9B
out 0x40,al
sti
pop es
pop dx
pop bx
pop ax
ret

;unhookints
;purpose: give back the normal pit speed (18.2 per second) and the old vectors
;inputs: none
;outputs: none
;registers changed: none
unhookints:
push ax
push dx
push ds
cli
mov al,0x36
out 0x43,al
mov al,0
out 0x40,al
out 0x40,al
mov dx,[old_timer_off]
mov ax,[old_timer_seg]
mov ds,ax
mov ax,0x2508
int 0x21
pop ds
push ds
mov dx,[old_kb_off]
mov ax,[old_kb_seg]
mov ds,ax
mov ax,0x2509
int 0x21
pop ds
sti
pop dx
pop ax
ret

;kbisr
;purpose: keyboard interrupt handler (int 09h)
;         press: keys[code] = 1 and hits[code] = 1, release (bit 7): keys[code] = 0
;inputs: scan code from port 60h
;outputs: keys, hits
;registers changed: none
kbisr:
push ax
push bx
in al,0x60
cmp al,0xE0
je kbisr_done
mov bl,al
and bl,0x7F
mov bh,0
test al,0x80
jnz kbisr_release
mov byte [cs:keys+bx],1
mov byte [cs:hits+bx],1
jmp kbisr_done
kbisr_release:
mov byte [cs:keys+bx],0
kbisr_done:
mov al,0x20
out 0x20,al
pop bx
pop ax
iret

;timerisr
;purpose: timer interrupt handler (int 08h), 30 ticks per second
;         counts ticks, and calls the old dos handler about 18.2 times
;         per second so the dos clock stays right
;inputs: none
;outputs: tick_count
;registers changed: none
timerisr:
push ax
inc word [cs:tick_count]
mov ax,[cs:pit_acc]
add ax,39773
mov [cs:pit_acc],ax
jc timerisr_chain
mov al,0x20
out 0x20,al
pop ax
iret
timerisr_chain:
pop ax
jmp far [cs:old_timer_off]

;waittick
;purpose: wait until at least one new timer tick has come
;         (30 frames per second), then set elapsed = ticks gone
;inputs: none
;outputs: elapsed
;registers changed: none
waittick:
push ax
waittick_loop:
mov ax,[tick_count]
cmp ax,[last_tick]
je waittick_loop
mov ax,[tick_count]
sub ax,[last_tick]
mov [elapsed],ax
mov ax,[tick_count]
mov [last_tick],ax
pop ax
ret

;clearhits
;purpose: forget all key presses that were not used yet
;inputs: none
;outputs: hits all 0
;registers changed: none
clearhits:
push ax
push cx
push di
push es
push ds
pop es
mov di,hits
mov cx,64
mov ax,0
cld
rep stosw
pop es
pop di
pop cx
pop ax
ret

;========================================
;level map helpers (module 3 and 10)
;========================================

;gettile
;purpose: tile code at a world pixel position
;         above or below the map = sky (0), left or right of the level = wall (1)
;inputs (stack, pushed in this order): px, py
;outputs: ax = tile code
;registers changed: ax
gettile:
push bp
mov bp,sp
push bx
push cx
push dx
mov ax,[bp+4]
cmp ax,0
jl gettile_sky
cmp ax,192
jge gettile_sky
mov bx,[bp+6]
cmp bx,960
jae gettile_wall
mov cl,4
shr ax,cl
mov dx,60
mul dx
shr bx,cl
add bx,ax
mov al,[working_map+bx]
mov ah,0
jmp gettile_done
gettile_sky:
mov ax,0
jmp gettile_done
gettile_wall:
mov ax,1
gettile_done:
pop dx
pop cx
pop bx
pop bp
ret 4

;settile
;purpose: change one tile of the working map (position must be inside the map)
;inputs (stack, pushed in this order): px, py, new code
;outputs: none
;registers changed: none
settile:
push bp
mov bp,sp
push ax
push bx
push cx
push dx
mov ax,[bp+6]
mov bx,[bp+8]
mov cl,4
shr ax,cl
mov dx,60
mul dx
shr bx,cl
add bx,ax
mov al,[bp+4]
mov [working_map+bx],al
pop dx
pop cx
pop bx
pop ax
pop bp
ret 6

;solidat
;purpose: is the tile at a world pixel position solid (codes 1 to 7)?
;inputs (stack, pushed in this order): px, py
;outputs: ax = 1 solid, 0 not solid
;registers changed: ax
solidat:
push bp
mov bp,sp
push word [bp+6]
push word [bp+4]
call gettile
cmp ax,1
jb solidat_no
cmp ax,7
ja solidat_no
mov ax,1
jmp solidat_done
solidat_no:
mov ax,0
solidat_done:
pop bp
ret 4

;resetmap
;purpose: copy the original map into the working map (rep movsb)
;inputs: none
;outputs: working_map
;registers changed: none
resetmap:
push cx
push si
push di
push es
push ds
pop es
mov si,original_map
mov di,working_map
mov cx,720
cld
rep movsb
pop es
pop di
pop si
pop cx
ret

;rectoverlap
;purpose: do two rectangles overlap?
;inputs (stack, pushed in this order): x1, y1, w1, h1, x2, y2, w2, h2
;outputs: ax = 1 overlap, 0 no overlap
;registers changed: ax
rectoverlap:
push bp
mov bp,sp
mov ax,[bp+10]
add ax,[bp+6]
cmp [bp+18],ax
jge rectoverlap_no
mov ax,[bp+18]
add ax,[bp+14]
cmp [bp+10],ax
jge rectoverlap_no
mov ax,[bp+8]
add ax,[bp+4]
cmp [bp+16],ax
jge rectoverlap_no
mov ax,[bp+16]
add ax,[bp+12]
cmp [bp+8],ax
jge rectoverlap_no
mov ax,1
jmp rectoverlap_done
rectoverlap_no:
mov ax,0
rectoverlap_done:
pop bp
ret 16

;moveaxis
;purpose: add an 8.8 velocity to a position (word pixels + fraction byte)
;         the high byte of the velocity is sign extended into dx
;inputs (stack, pushed in this order): address of position, address of fraction, velocity
;outputs: position and fraction changed
;registers changed: none
moveaxis:
push bp
mov bp,sp
push ax
push bx
push dx
mov ax,[bp+4]
mov dl,ah
mov dh,0
test dl,0x80
jz moveaxis_add
mov dh,0xFF
moveaxis_add:
mov bx,[bp+6]
add [bx],al
mov bx,[bp+8]
adc [bx],dx
pop dx
pop bx
pop ax
pop bp
ret 6

;========================================
;score, coins, lives (module 13)
;========================================

;addscore
;purpose: add points to the 32-bit score, never more than 999999
;inputs (stack): points
;outputs: score_lo, score_hi
;registers changed: none
addscore:
push bp
mov bp,sp
push ax
mov ax,[bp+4]
add [score_lo],ax
adc word [score_hi],0
cmp word [score_hi],0x000F
jb addscore_done
ja addscore_clamp
cmp word [score_lo],0x423F
jbe addscore_done
addscore_clamp:
mov word [score_hi],0x000F
mov word [score_lo],0x423F
addscore_done:
pop ax
pop bp
ret 2

;addlife
;purpose: one more life (at most 99)
;inputs: none
;outputs: lives
;registers changed: none
addlife:
cmp word [lives],99
jae addlife_done
inc word [lives]
addlife_done:
ret

;addcoin
;purpose: one coin = 200 points, every 100 coins = one life
;inputs: none
;outputs: coins, score, lives
;registers changed: none
addcoin:
push ax
inc word [coins]
mov ax,200
push ax
call addscore
cmp word [coins],100
jb addcoin_done
mov word [coins],0
call addlife
addcoin_done:
pop ax
ret

;givestomp
;purpose: points for a stomp, more for each stomp before landing
;         (100 200 400 500 800 1000 2000 4000 5000 8000, then 1 life each)
;inputs: stomp_chain
;outputs: score or lives, stomp_chain + 1
;registers changed: none
givestomp:
push ax
push bx
mov bx,[stomp_chain]
cmp bx,10
jae givestomp_life
shl bx,1
mov ax,[chain_points+bx]
push ax
call addscore
inc word [stomp_chain]
jmp givestomp_done
givestomp_life:
call addlife
givestomp_done:
pop bx
pop ax
ret

;========================================
;hero (modules 9, 10, 13)
;========================================

;heroheight
;purpose: height of the hero (16 small, 32 super)
;inputs: form
;outputs: ax = height
;registers changed: ax
heroheight:
mov ax,16
cmp byte [form],0
je heroheight_done
mov ax,32
heroheight_done:
ret

;killhero
;purpose: start the dying state
;         normal death: small hop up, pit death: no hop
;inputs (stack): 1 = fell in a pit, 0 = other death
;outputs: game_state = 3
;registers changed: none
killhero:
push bp
mov bp,sp
push ax
mov al,[bp+4]
mov [death_pit],al
mov byte [form],0
mov byte [hp],0
mov word [hero_vx],0
mov word [hero_vy],0xFA00
cmp al,0
je killhero_set
mov word [hero_vy],0
killhero_set:
mov word [invuln_timer],0
mov word [game_state],3
mov word [state_timer],0
pop ax
pop bp
ret 2

;hurthero
;purpose: hero touched an enemy: super becomes small (60 safe frames),
;         small dies
;inputs: form
;outputs: form, hp, invuln_timer or game_state
;registers changed: none
hurthero:
push ax
cmp byte [form],0
je hurthero_kill
mov byte [form],0
mov byte [hp],1
add word [hero_y],16
mov word [invuln_timer],60
jmp hurthero_done
hurthero_kill:
mov ax,0
push ax
call killhero
hurthero_done:
pop ax
ret

;herowallhit
;purpose: is there a solid tile in a column at the hero's
;         top + 1, middle and bottom - 2 rows?
;inputs (stack): px
;outputs: ax = 1 solid, 0 free
;registers changed: ax
herowallhit:
push bp
mov bp,sp
push bx
push cx
call heroheight
mov cx,ax
mov bx,[hero_y]
inc bx
push word [bp+4]
push bx
call solidat
cmp ax,0
jne herowallhit_done
mov bx,cx
shr bx,1
add bx,[hero_y]
push word [bp+4]
push bx
call solidat
cmp ax,0
jne herowallhit_done
mov bx,[hero_y]
add bx,cx
sub bx,2
push word [bp+4]
push bx
call solidat
herowallhit_done:
pop cx
pop bx
pop bp
ret 2

;herowalls
;purpose: stop the hero at walls after moving in x
;         hero box is x+2 to x+13 (12 pixels wide)
;inputs: hero_x, hero_vx
;outputs: hero_x, hero_xf, hero_vx
;registers changed: none
herowalls:
push ax
push cx
cmp word [hero_vx],0
je herowalls_done
jl herowalls_left
mov ax,[hero_x]
add ax,13
push ax
call herowallhit
cmp ax,0
je herowalls_done
mov ax,[hero_x]
add ax,13
and ax,0xFFF0
sub ax,14
jmp herowalls_stop
herowalls_left:
mov ax,[hero_x]
add ax,2
push ax
call herowallhit
cmp ax,0
je herowalls_done
mov ax,[hero_x]
add ax,2
and ax,0xFFF0
add ax,14
herowalls_stop:
mov [hero_x],ax
mov byte [hero_xf],0
mov word [hero_vx],0
herowalls_done:
pop cx
pop ax
ret

;triggerblock
;purpose: hero's head hit a tile: brick breaks (super only, 50 points),
;         question block gives a coin or a mushroom and becomes used
;inputs (stack, pushed in this order): px, py
;outputs: ax = 1 if it was a block, 0 if not
;registers changed: ax
triggerblock:
push bp
mov bp,sp
push bx
push dx
push word [bp+6]
push word [bp+4]
call gettile
cmp ax,2
je triggerblock_brick
cmp ax,3
je triggerblock_coin
cmp ax,4
je triggerblock_mush
cmp ax,5
je triggerblock_hit
mov ax,0
jmp triggerblock_done
triggerblock_brick:
cmp byte [form],0
je triggerblock_hit
push word [bp+6]
push word [bp+4]
mov ax,0
push ax
call settile
mov ax,50
push ax
call addscore
jmp triggerblock_hit
triggerblock_coin:
mov dx,2
call addcoin
jmp triggerblock_used
triggerblock_mush:
mov dx,1
triggerblock_used:
push word [bp+6]
push word [bp+4]
mov ax,5
push ax
call settile
push dx
mov ax,[bp+6]
and ax,0xFFF0
push ax
mov ax,[bp+4]
and ax,0xFFF0
sub ax,16
push ax
call spawnitem
triggerblock_hit:
mov ax,1
triggerblock_done:
pop dx
pop bx
pop bp
ret 4

;herofloor
;purpose: after moving in y: land on the ground, or bump the head
;         feet probes at x+3 and x+12, head probes at the same columns
;inputs: hero_x, hero_y, hero_vy
;outputs: hero_y, hero_vy, on_ground, stomp_chain
;registers changed: none
herofloor:
push ax
push bx
push cx
call heroheight
mov cx,ax
cmp word [hero_vy],0
jl herofloor_up
mov bx,[hero_y]
add bx,cx
mov ax,[hero_x]
add ax,3
push ax
push bx
call solidat
cmp ax,0
jne herofloor_land
mov ax,[hero_x]
add ax,12
push ax
push bx
call solidat
cmp ax,0
jne herofloor_land
mov byte [on_ground],0
jmp herofloor_done
herofloor_land:
mov ax,bx
and ax,0xFFF0
sub ax,cx
mov [hero_y],ax
mov byte [hero_yf],0
mov word [hero_vy],0
mov byte [on_ground],1
mov word [stomp_chain],0
jmp herofloor_done
herofloor_up:
mov bx,[hero_y]
mov ax,[hero_x]
add ax,3
push ax
push bx
call solidat
cmp ax,0
jne herofloor_bump
mov ax,[hero_x]
add ax,12
push ax
push bx
call solidat
cmp ax,0
je herofloor_done
herofloor_bump:
mov ax,[hero_x]
add ax,8
push ax
push bx
call triggerblock
cmp ax,0
jne herofloor_snap
mov ax,[hero_x]
add ax,3
push ax
push bx
call triggerblock
cmp ax,0
jne herofloor_snap
mov ax,[hero_x]
add ax,12
push ax
push bx
call triggerblock
herofloor_snap:
mov ax,bx
and ax,0xFFF0
add ax,16
mov [hero_y],ax
mov byte [hero_yf],0
mov word [hero_vy],0
herofloor_done:
pop cx
pop bx
pop ax
ret

;herospeed
;purpose: left / right input: accelerate, brake, or friction
;         shift held = run speed
;inputs: keys, hero_vx
;outputs: hero_vx, facing
;registers changed: none
herospeed:
push ax
push bx
mov bx,0x0180
cmp byte [keys+0x2A],0
je herospeed_input
mov bx,0x0280
herospeed_input:
mov ax,[hero_vx]
cmp byte [keys+0x4B],0
je herospeed_noleft
cmp byte [keys+0x4D],0
jne herospeed_friction
mov byte [facing],1
cmp ax,0
jle herospeed_leftacc
sub ax,0x0030
jmp herospeed_store
herospeed_leftacc:
sub ax,0x0018
neg bx
cmp ax,bx
jge herospeed_store
mov ax,bx
jmp herospeed_store
herospeed_noleft:
cmp byte [keys+0x4D],0
je herospeed_friction
mov byte [facing],0
cmp ax,0
jge herospeed_rightacc
add ax,0x0030
jmp herospeed_store
herospeed_rightacc:
add ax,0x0018
cmp ax,bx
jle herospeed_store
mov ax,bx
jmp herospeed_store
herospeed_friction:
cmp ax,0
je herospeed_store
jl herospeed_fricneg
sub ax,0x0010
cmp ax,0
jge herospeed_store
mov ax,0
jmp herospeed_store
herospeed_fricneg:
add ax,0x0010
cmp ax,0
jle herospeed_store
mov ax,0
herospeed_store:
mov [hero_vx],ax
pop bx
pop ax
ret

;herojump
;purpose: jump when space is pressed on the ground, short jump when
;         space is let go early, then gravity (max fall speed)
;inputs: hits, keys, on_ground, hero_vy
;outputs: hero_vy, on_ground
;registers changed: none
herojump:
push ax
cmp byte [hits+0x39],0
je herojump_cut
mov byte [hits+0x39],0
cmp byte [on_ground],0
je herojump_cut
mov word [hero_vy],0xF940
mov byte [on_ground],0
herojump_cut:
cmp byte [keys+0x39],0
jne herojump_gravity
cmp word [hero_vy],0xFD00
jge herojump_gravity
mov word [hero_vy],0xFD00
herojump_gravity:
mov ax,[hero_vy]
add ax,0x0060
cmp ax,0x0700
jle herojump_store
mov ax,0x0700
herojump_store:
mov [hero_vy],ax
pop ax
ret

;updatehero
;purpose: one frame of hero movement: input, move x, walls, screen edges,
;         move y, floor and ceiling, pit
;inputs: keys, hero variables
;outputs: hero variables
;registers changed: none
updatehero:
push ax
call herospeed
call herojump
mov ax,hero_x
push ax
mov ax,hero_xf
push ax
push word [hero_vx]
call moveaxis
call herowalls
mov ax,[hero_x]
cmp ax,[camera_x]
jge updatehero_leftok
mov ax,[camera_x]
mov [hero_x],ax
mov byte [hero_xf],0
mov word [hero_vx],0
updatehero_leftok:
cmp word [hero_x],944
jle updatehero_rightok
mov word [hero_x],944
mov word [hero_vx],0
updatehero_rightok:
mov ax,[hero_y]
mov [hero_prev_y],ax
mov ax,hero_y
push ax
mov ax,hero_yf
push ax
push word [hero_vy]
call moveaxis
call herofloor
cmp word [hero_y],192
jl updatehero_done
mov ax,1
push ax
call killhero
updatehero_done:
pop ax
ret

;takecoin
;purpose: if the tile at this point is a coin, take it
;inputs (stack, pushed in this order): px, py
;outputs: map, coins, score
;registers changed: none
takecoin:
push bp
mov bp,sp
push ax
push word [bp+6]
push word [bp+4]
call gettile
cmp ax,8
jne takecoin_done
push word [bp+6]
push word [bp+4]
mov ax,0
push ax
call settile
call addcoin
takecoin_done:
pop ax
pop bp
ret 4

;isflag
;purpose: is the tile at this point the pole or the flag top?
;inputs (stack, pushed in this order): px, py
;outputs: ax = 1 yes, 0 no
;registers changed: ax
isflag:
push bp
mov bp,sp
push word [bp+6]
push word [bp+4]
call gettile
cmp ax,9
je isflag_yes
cmp ax,10
je isflag_yes
mov ax,0
jmp isflag_done
isflag_yes:
mov ax,1
isflag_done:
pop bp
ret 4

;flagreached
;purpose: points by the row of the hero's feet on the pole
;         (row 2-3 5000, 4 2000, 5 800, 6-7 400, lower 100), start win sequence
;inputs: hero_y, form
;outputs: score, game_state = 5
;registers changed: none
flagreached:
push ax
push bx
push cx
mov byte [flag_hit],1
call heroheight
mov bx,[hero_y]
add bx,ax
dec bx
mov cl,4
sar bx,cl
mov ax,5000
cmp bx,3
jle flagreached_add
mov ax,2000
cmp bx,4
je flagreached_add
mov ax,800
cmp bx,5
je flagreached_add
mov ax,400
cmp bx,7
jle flagreached_add
mov ax,100
flagreached_add:
push ax
call addscore
mov word [hero_x],904
mov byte [hero_xf],0
mov word [hero_vx],0
mov word [hero_vy],0
mov byte [facing],0
mov word [game_state],5
mov word [state_timer],0
pop cx
pop bx
pop ax
ret

;herotouch
;purpose: coins the hero touches (4 points inside the hero),
;         and the flag pole (column just right of the hero)
;inputs: hero_x, hero_y
;outputs: map, score, maybe game_state
;registers changed: none
herotouch:
push ax
push bx
push cx
push dx
call heroheight
mov cx,ax
mov ax,[hero_x]
add ax,4
mov dx,[hero_x]
add dx,11
mov bx,[hero_y]
add bx,4
push ax
push bx
call takecoin
push dx
push bx
call takecoin
mov bx,[hero_y]
add bx,cx
sub bx,5
push ax
push bx
call takecoin
push dx
push bx
call takecoin
cmp byte [flag_hit],0
jne herotouch_done
mov dx,[hero_x]
add dx,14
mov bx,[hero_y]
sub bx,2
push dx
push bx
call isflag
cmp ax,0
jne herotouch_flag
add bx,4
push dx
push bx
call isflag
cmp ax,0
jne herotouch_flag
mov bx,cx
shr bx,1
add bx,[hero_y]
push dx
push bx
call isflag
cmp ax,0
je herotouch_done
herotouch_flag:
call flagreached
herotouch_done:
pop dx
pop cx
pop bx
pop ax
ret

;updatecamera
;purpose: camera follows the hero after screen x 160, never goes back,
;         at most 640
;inputs: hero_x, camera_x
;outputs: camera_x
;registers changed: none
updatecamera:
push ax
mov ax,[hero_x]
sub ax,160
cmp ax,[camera_x]
jle updatecamera_done
cmp ax,640
jle updatecamera_set
mov ax,640
updatecamera_set:
mov [camera_x],ax
updatecamera_done:
pop ax
ret

;========================================
;enemies and items (modules 11 and 12)
;========================================

;fallphysics
;purpose: gravity, move in y, land on solid tiles (for a 16 x 16 record)
;inputs (stack): record address
;outputs: y, vy, y fraction, on ground byte of the record
;registers changed: none
fallphysics:
push bp
mov bp,sp
push ax
push bx
push si
mov si,[bp+4]
mov ax,[si+8]
add ax,0x0060
cmp ax,0x0700
jle fallphysics_vyok
mov ax,0x0700
fallphysics_vyok:
mov [si+8],ax
mov ax,si
add ax,4
push ax
mov ax,si
add ax,11
push ax
push word [si+8]
call moveaxis
mov bx,[si+4]
add bx,16
mov ax,[si+2]
add ax,3
push ax
push bx
call solidat
cmp ax,0
jne fallphysics_land
mov ax,[si+2]
add ax,12
push ax
push bx
call solidat
cmp ax,0
jne fallphysics_land
mov byte [si+15],0
jmp fallphysics_done
fallphysics_land:
mov ax,bx
and ax,0xFFF0
sub ax,16
mov [si+4],ax
mov byte [si+11],0
mov word [si+8],0
mov byte [si+15],1
fallphysics_done:
pop si
pop bx
pop ax
pop bp
ret 2

;walkphysics
;purpose: move in x, turn around at a wall (for a 16 x 16 record)
;inputs (stack): record address
;outputs: x, x fraction, vx of the record
;registers changed: none
walkphysics:
push bp
mov bp,sp
push ax
push bx
push cx
push dx
push si
mov si,[bp+4]
mov dx,[si+2]
mov cl,[si+10]
mov ax,si
add ax,2
push ax
mov ax,si
add ax,10
push ax
push word [si+6]
call moveaxis
mov bx,[si+4]
add bx,8
mov ax,[si+2]
cmp word [si+6],0
jl walkphysics_probe
add ax,15
walkphysics_probe:
push ax
push bx
call solidat
cmp ax,0
je walkphysics_done
mov [si+2],dx
mov [si+10],cl
neg word [si+6]
walkphysics_done:
pop si
pop dx
pop cx
pop bx
pop ax
pop bp
ret 2

;offscreen
;purpose: should a record be removed? (fell below the map,
;         or more than 32 pixels left of the camera)
;inputs (stack): record address
;outputs: ax = 1 remove, 0 keep
;registers changed: ax
offscreen:
push bp
mov bp,sp
push si
mov si,[bp+4]
cmp word [si+4],192
jge offscreen_yes
mov ax,[camera_x]
sub ax,32
cmp [si+2],ax
jl offscreen_yes
mov ax,0
jmp offscreen_done
offscreen_yes:
mov ax,1
offscreen_done:
pop si
pop bp
ret 2

;turtleedge
;purpose: a walking turtle on the ground turns around at an edge
;inputs (stack): record address
;outputs: vx of the record
;registers changed: none
turtleedge:
push bp
mov bp,sp
push ax
push bx
push si
mov si,[bp+4]
cmp byte [si],2
jne turtleedge_done
cmp byte [si+1],1
jne turtleedge_done
cmp byte [si+15],0
je turtleedge_done
mov bx,[si+4]
add bx,16
mov ax,[si+2]
cmp word [si+6],0
jl turtleedge_left
add ax,16
jmp turtleedge_probe
turtleedge_left:
dec ax
turtleedge_probe:
push ax
push bx
call solidat
cmp ax,0
jne turtleedge_done
neg word [si+6]
turtleedge_done:
pop si
pop bx
pop ax
pop bp
ret 2

;updateenemy
;purpose: one frame of one enemy: wake up near the screen, remove when
;         gone, flat grub timer, shell grace frames, gravity and walking
;inputs (stack): record address
;outputs: the record
;registers changed: none
updateenemy:
push bp
mov bp,sp
push ax
push si
mov si,[bp+4]
cmp byte [si],0
je updateenemy_done
cmp byte [si+1],0
jne updateenemy_awake
mov ax,[camera_x]
add ax,336
cmp [si+2],ax
jge updateenemy_done
mov byte [si+1],1
updateenemy_awake:
push si
call offscreen
cmp ax,0
jne updateenemy_remove
cmp byte [si+1],2
jne updateenemy_move
dec word [si+12]
jnz updateenemy_done
updateenemy_remove:
mov byte [si],0
jmp updateenemy_done
updateenemy_move:
cmp byte [si+14],0
je updateenemy_fall
dec byte [si+14]
updateenemy_fall:
push si
call fallphysics
cmp byte [si+1],4
je updateenemy_done
push si
call walkphysics
push si
call turtleedge
updateenemy_done:
pop si
pop ax
pop bp
ret 2

;updateenemies
;purpose: update all 8 enemy records
;inputs: enemies
;outputs: enemies
;registers changed: none
updateenemies:
push cx
push si
mov si,enemies
mov cx,8
updateenemies_loop:
push si
call updateenemy
add si,16
loop updateenemies_loop
pop si
pop cx
ret

;isactive
;purpose: can this enemy touch things? (walking, shell still, shell sliding)
;inputs (stack): record address
;outputs: ax = 1 yes, 0 no
;registers changed: ax
isactive:
push bp
mov bp,sp
push si
mov si,[bp+4]
mov ax,0
cmp byte [si],0
je isactive_done
cmp byte [si+1],1
je isactive_yes
cmp byte [si+1],4
je isactive_yes
cmp byte [si+1],5
jne isactive_done
isactive_yes:
mov ax,1
isactive_done:
pop si
pop bp
ret 2

;enemyoverlap
;purpose: do two 16 x 16 records overlap?
;inputs (stack, pushed in this order): address 1, address 2
;outputs: ax = 1 yes, 0 no
;registers changed: ax
enemyoverlap:
push bp
mov bp,sp
push bx
push si
push di
mov si,[bp+6]
mov di,[bp+4]
mov bx,16
push word [si+2]
push word [si+4]
push bx
push bx
push word [di+2]
push word [di+4]
push bx
push bx
call rectoverlap
pop di
pop si
pop bx
pop bp
ret 4

;enemyclash
;purpose: two enemies touch: a sliding shell kills the other (500 points),
;         two walkers turn away from each other
;inputs (stack, pushed in this order): address 1, address 2
;outputs: the records, score
;registers changed: none
enemyclash:
push bp
mov bp,sp
push ax
push si
push di
mov si,[bp+6]
mov di,[bp+4]
mov ax,500
cmp byte [si+1],5
jne enemyclash_firstnot
mov byte [di],0
push ax
call addscore
cmp byte [di+1],5
jne enemyclash_done
mov byte [si],0
push ax
call addscore
jmp enemyclash_done
enemyclash_firstnot:
cmp byte [di+1],5
jne enemyclash_walkers
mov byte [si],0
push ax
call addscore
jmp enemyclash_done
enemyclash_walkers:
mov ax,[si+2]
cmp ax,[di+2]
jle enemyclash_order
mov ax,si
mov si,di
mov di,ax
enemyclash_order:
cmp byte [si+1],1
jne enemyclash_second
cmp word [si+6],0
jle enemyclash_second
neg word [si+6]
enemyclash_second:
cmp byte [di+1],1
jne enemyclash_done
cmp word [di+6],0
jge enemyclash_done
neg word [di+6]
enemyclash_done:
pop di
pop si
pop ax
pop bp
ret 4

;enemyvsenemy
;purpose: check every pair of active enemies
;inputs: enemies
;outputs: enemies, score
;registers changed: none
enemyvsenemy:
push ax
push si
push di
mov si,enemies
enemyvsenemy_outer:
push si
call isactive
cmp ax,0
je enemyvsenemy_nexti
mov di,si
enemyvsenemy_inner:
add di,16
cmp di,enemies+128
jae enemyvsenemy_nexti
push di
call isactive
cmp ax,0
je enemyvsenemy_inner
push si
push di
call enemyoverlap
cmp ax,0
je enemyvsenemy_inner
push si
push di
call enemyclash
cmp byte [si],0
jne enemyvsenemy_inner
enemyvsenemy_nexti:
add si,16
cmp si,enemies+128
jb enemyvsenemy_outer
pop di
pop si
pop ax
ret

;kickshell
;purpose: kick a still shell away from the hero (3 pixels per frame),
;         8 grace frames so it cannot hurt the hero at once, 400 points
;inputs (stack): record address
;outputs: the record, score
;registers changed: none
kickshell:
push bp
mov bp,sp
push ax
push bx
push si
mov si,[bp+4]
mov byte [si+1],5
mov byte [si+14],8
mov word [si+6],0x0300
mov ax,[hero_x]
mov bx,[si+2]
cmp ax,bx
jle kickshell_score
mov word [si+6],0xFD00
kickshell_score:
mov ax,400
push ax
call addscore
pop si
pop bx
pop ax
pop bp
ret 2

;herohit
;purpose: hero touches an enemy: stomp from above, kick a still shell,
;         or get hurt
;         stomp = falling and the feet were at most at enemy y + 8 last frame
;inputs (stack): record address
;outputs: ax = 1 if the hero was hurt, 0 if not
;registers changed: ax
herohit:
push bp
mov bp,sp
push bx
push dx
push si
mov si,[bp+4]
cmp word [hero_vy],0
jle herohit_side
call heroheight
mov bx,[hero_prev_y]
add bx,ax
mov dx,[si+4]
add dx,8
cmp bx,dx
jg herohit_side
cmp byte [si+1],4
je herohit_kickstomp
cmp byte [si],1
jne herohit_shellit
mov byte [si+1],2
mov word [si+12],30
jmp herohit_stomped
herohit_shellit:
mov byte [si+1],4
mov word [si+6],0
herohit_stomped:
call givestomp
jmp herohit_bounce
herohit_kickstomp:
push si
call kickshell
herohit_bounce:
mov word [hero_vy],0xFC00
cmp byte [keys+0x39],0
je herohit_place
mov word [hero_vy],0xFA00
herohit_place:
call heroheight
mov bx,[si+4]
sub bx,ax
mov [hero_y],bx
mov byte [hero_yf],0
mov byte [on_ground],0
mov ax,0
jmp herohit_done
herohit_side:
cmp byte [si+1],4
jne herohit_notstill
push si
call kickshell
mov ax,0
jmp herohit_done
herohit_notstill:
cmp byte [si+1],5
jne herohit_hurt
cmp byte [si+14],0
je herohit_hurt
mov ax,0
jmp herohit_done
herohit_hurt:
call hurthero
mov ax,1
herohit_done:
pop si
pop dx
pop bx
pop bp
ret 2

;herovsenemies
;purpose: check the hero box (x+2, y, 12, height) against every active enemy
;         nothing happens while the hero is blinking (invuln_timer > 0)
;inputs: hero, enemies
;outputs: hero, enemies, score
;registers changed: none
herovsenemies:
push ax
push bx
push cx
push si
cmp word [invuln_timer],0
jne herovsenemies_done
mov si,enemies
mov cx,8
herovsenemies_loop:
push si
call isactive
cmp ax,0
je herovsenemies_next
mov ax,[hero_x]
add ax,2
push ax
push word [hero_y]
mov ax,12
push ax
call heroheight
push ax
push word [si+2]
push word [si+4]
mov ax,16
push ax
push ax
call rectoverlap
cmp ax,0
je herovsenemies_next
push si
call herohit
cmp ax,0
jne herovsenemies_done
herovsenemies_next:
add si,16
loop herovsenemies_loop
herovsenemies_done:
pop si
pop cx
pop bx
pop ax
ret

;spawnitem
;purpose: put a mushroom or a popping coin in a free item record
;inputs (stack, pushed in this order): type (1 mushroom, 2 coin), x, y
;outputs: items
;registers changed: none
spawnitem:
push bp
mov bp,sp
push ax
push bx
push cx
mov bx,items
mov cx,4
spawnitem_find:
cmp byte [bx],0
je spawnitem_found
add bx,16
loop spawnitem_find
jmp spawnitem_done
spawnitem_found:
mov al,[bp+8]
mov [bx],al
mov byte [bx+1],1
mov ax,[bp+6]
mov [bx+2],ax
mov ax,[bp+4]
mov [bx+4],ax
mov word [bx+6],0x0100
mov word [bx+8],0
mov byte [bx+10],0
mov byte [bx+11],0
mov word [bx+12],16
cmp byte [bx],2
jne spawnitem_done
mov word [bx+6],0
mov word [bx+8],0xFB00
spawnitem_done:
pop cx
pop bx
pop ax
pop bp
ret 6

;updateitem
;purpose: one frame of one item
;         mushroom: walks like a grub, popping coin: flies up and goes
;inputs (stack): record address
;outputs: the record
;registers changed: none
updateitem:
push bp
mov bp,sp
push ax
push si
mov si,[bp+4]
cmp byte [si],0
je updateitem_done
cmp byte [si],2
je updateitem_coin
push si
call fallphysics
push si
call walkphysics
push si
call offscreen
cmp ax,0
je updateitem_done
mov byte [si],0
jmp updateitem_done
updateitem_coin:
mov ax,si
add ax,4
push ax
mov ax,si
add ax,11
push ax
push word [si+8]
call moveaxis
add word [si+8],0x0060
dec word [si+12]
jnz updateitem_done
mov byte [si],0
updateitem_done:
pop si
pop ax
pop bp
ret 2

;updateitems
;purpose: update all 4 item records
;inputs: items
;outputs: items
;registers changed: none
updateitems:
push cx
push si
mov si,items
mov cx,4
updateitems_loop:
push si
call updateitem
add si,16
loop updateitems_loop
pop si
pop cx
ret

;herovsitems
;purpose: hero takes a mushroom: 1000 points, small becomes super (hp 2)
;inputs: hero, items
;outputs: hero, items, score
;registers changed: none
herovsitems:
push ax
push cx
push si
mov si,items
mov cx,4
herovsitems_loop:
cmp byte [si],1
jne herovsitems_next
mov ax,[hero_x]
add ax,2
push ax
push word [hero_y]
mov ax,12
push ax
call heroheight
push ax
push word [si+2]
push word [si+4]
mov ax,16
push ax
push ax
call rectoverlap
cmp ax,0
je herovsitems_next
mov byte [si],0
mov ax,1000
push ax
call addscore
cmp byte [form],0
jne herovsitems_next
mov byte [form],1
mov byte [hp],2
sub word [hero_y],16
herovsitems_next:
add si,16
loop herovsitems_loop
pop si
pop cx
pop ax
ret

;========================================
;new game and new life (module 15)
;========================================

;newgame
;purpose: score 0, coins 0, 3 lives, small hero, then start a life
;inputs: none
;outputs: game variables
;registers changed: none
newgame:
mov word [score_lo],0
mov word [score_hi],0
mov word [coins],0
mov word [lives],3
call startlife
ret

;startlife
;purpose: fresh level for a new life: map, enemies, items, hero, camera,
;         300 seconds, state playing
;inputs: none
;outputs: game variables
;registers changed: none
startlife:
push ax
push cx
push si
push di
push es
call resetmap
push ds
pop es
cld
mov si,enemy_start
mov di,enemies
mov cx,128
rep movsb
mov di,items
mov cx,64
mov al,0
rep stosb
mov word [hero_x],32
mov byte [hero_xf],0
mov word [hero_y],144
mov byte [hero_yf],0
mov word [hero_prev_y],144
mov word [hero_vx],0
mov word [hero_vy],0
mov byte [on_ground],1
mov byte [facing],0
mov byte [form],0
mov byte [hp],1
mov word [invuln_timer],0
mov word [stomp_chain],0
mov byte [hero_hidden],0
mov byte [flag_hit],0
mov word [camera_x],0
mov word [time_left],300
mov word [sec_ticks],0
mov word [state_timer],0
mov word [game_state],1
call clearhits
pop es
pop di
pop si
pop cx
pop ax
ret

;========================================
;drawing the world (modules 6 and 13)
;========================================

;drawitems
;purpose: draw all items (mushroom or coin) at their world positions
;inputs: items
;outputs: none
;registers changed: none
drawitems:
push ax
push cx
push si
mov si,items
mov cx,4
drawitems_loop:
cmp byte [si],0
je drawitems_next
push word [si+2]
push word [si+4]
mov ax,spr_mushroom
cmp byte [si],1
je drawitems_draw
mov ax,spr_coin
drawitems_draw:
push ax
mov ax,0
push ax
call drawentity
drawitems_next:
add si,16
loop drawitems_loop
pop si
pop cx
pop ax
ret

;drawenemies
;purpose: draw all awake enemies with the right picture
;         grub walking: mirror every 8 frames, turtle: faces where it walks
;inputs: enemies, frame_count
;outputs: none
;registers changed: none
drawenemies:
push ax
push bx
push cx
push si
mov si,enemies
mov cx,8
drawenemies_loop:
cmp byte [si],0
je drawenemies_next
cmp byte [si+1],0
je drawenemies_next
mov bx,0
cmp byte [si+1],4
jae drawenemies_shell
cmp byte [si],2
je drawenemies_turtle
mov ax,spr_grub_flat
cmp byte [si+1],2
je drawenemies_draw
mov ax,spr_grub_walk
test word [frame_count],8
jz drawenemies_draw
mov bx,1
jmp drawenemies_draw
drawenemies_turtle:
mov ax,spr_turtle
cmp word [si+6],0
jge drawenemies_draw
mov bx,1
jmp drawenemies_draw
drawenemies_shell:
mov ax,spr_shell
drawenemies_draw:
push word [si+2]
push word [si+4]
push ax
push bx
call drawentity
drawenemies_next:
add si,16
loop drawenemies_loop
pop si
pop cx
pop bx
pop ax
ret

;drawhero
;purpose: draw the hero: stand / run / jump picture, small or super,
;         mirrored when facing left, blinking while invuln_timer > 0
;inputs: hero variables, frame_count
;outputs: none
;registers changed: none
drawhero:
push ax
push bx
cmp byte [hero_hidden],0
jne drawhero_done
cmp word [invuln_timer],0
je drawhero_pick
test word [frame_count],1
jnz drawhero_done
drawhero_pick:
;pose: 0 stand, 1 run, 2 jump (the 3 pictures are one after another)
push cx
mov ax,2
cmp byte [on_ground],0
je drawhero_form
mov ax,0
cmp word [hero_vx],0
je drawhero_form
test word [frame_count],4
jz drawhero_form
mov ax,1
drawhero_form:
mov bx,0
cmp byte [form],0
jne drawhero_big
mov cl,8
shl ax,cl
add ax,spr_hero_stand
jmp drawhero_posed
drawhero_big:
mov cl,9
shl ax,cl
add ax,spr_big_stand
mov bx,2
drawhero_posed:
pop cx
drawhero_face:
cmp byte [facing],0
je drawhero_draw
or bx,1
drawhero_draw:
push word [hero_x]
push word [hero_y]
push ax
push bx
call drawentity
drawhero_done:
pop bx
pop ax
ret

;drawhud
;purpose: top 16 pixels: SCORE, COINS, WORLD, TIME, LIVES, HP hearts
;inputs: score, coins, time_left, lives, hp
;outputs: none
;registers changed: none
drawhud:
push ax
push bx
push cx
push dx
mov ax,0
push ax
push ax
mov ax,320
push ax
mov ax,16
push ax
mov ax,0
push ax
call fillrect
mov bx,0
mov cx,15
mov dx,8
;labels (y = 0)
mov ax,4
push ax
push bx
mov ax,str_score
push ax
push cx
call drawtext
mov ax,64
push ax
push bx
mov ax,str_coins
push ax
push cx
call drawtext
mov ax,112
push ax
push bx
mov ax,str_world
push ax
push cx
call drawtext
mov ax,168
push ax
push bx
mov ax,str_time
push ax
push cx
call drawtext
mov ax,208
push ax
push bx
mov ax,str_lives
push ax
push cx
call drawtext
mov ax,264
push ax
push bx
mov ax,str_hp
push ax
push cx
call drawtext
;values (y = 8)
mov ax,4
push ax
push dx
push word [score_lo]
push word [score_hi]
mov ax,6
push ax
push cx
call drawnumber
mov ax,64
push ax
push dx
mov ax,str_x
push ax
mov ax,14
push ax
call drawtext
mov ax,72
push ax
push dx
push word [coins]
push bx
mov ax,2
push ax
push cx
call drawnumber
mov ax,120
push ax
push dx
mov ax,str_11
push ax
push cx
call drawtext
mov ax,168
push ax
push dx
push word [time_left]
push bx
mov ax,3
push ax
push cx
call drawnumber
mov ax,208
push ax
push dx
mov ax,str_x
push ax
push cx
call drawtext
mov ax,216
push ax
push dx
push word [lives]
push bx
mov ax,2
push ax
push cx
call drawnumber
;hearts: red (12) if hp is at least 1 / 2, else grey (8)
mov ax,264
push ax
push dx
mov ax,3
push ax
mov ax,8
cmp byte [hp],1
jb drawhud_heart1
mov ax,12
drawhud_heart1:
push ax
call drawchar
mov ax,272
push ax
push dx
mov ax,3
push ax
mov ax,8
cmp byte [hp],2
jb drawhud_heart2
mov ax,12
drawhud_heart2:
push ax
call drawchar
pop dx
pop cx
pop bx
pop ax
ret

;drawworld
;purpose: draw one full game frame into the buffer:
;         sky, map, black strip at the bottom, items, enemies, hero, hud
;inputs: everything
;outputs: none
;registers changed: none
drawworld:
push ax
mov ax,9
push ax
call clearbuffer
push word [camera_x]
call drawmap
mov ax,0
push ax
mov ax,192
push ax
mov ax,320
push ax
mov ax,8
push ax
mov ax,0
push ax
call fillrect
call drawitems
call drawenemies
call drawhero
call drawhud
pop ax
ret

;========================================
;game states (module 14 and 15)
;each state updates and draws one frame
;========================================

;st_title
;purpose: title screen: game name, START GAME / EXIT menu, team names
;         up / down choose, enter selects, esc exits
;inputs: hits
;outputs: game_state, quit_flag
;registers changed: none
st_title:
push ax
mov ax,0
push ax
call clearbuffer
mov ax,40
push ax
mov ax,30
push ax
mov ax,240
push ax
mov ax,40
push ax
mov ax,4
push ax
mov ax,14
push ax
call drawbox
mov ax,80
push ax
mov ax,46
push ax
mov ax,str_name
push ax
mov ax,15
push ax
call drawtext
mov ax,128
push ax
mov ax,100
push ax
mov ax,str_start
push ax
mov ax,15
push ax
call drawtext
mov ax,128
push ax
mov ax,116
push ax
mov ax,str_exit
push ax
mov ax,15
push ax
call drawtext
mov ax,112
push ax
mov ax,[menu_sel]
push cx
mov cl,4
shl ax,cl
pop cx
add ax,100
push ax
mov ax,str_arrow
push ax
mov ax,14
push ax
call drawtext
mov ax,64
push ax
mov ax,148
push ax
mov ax,str_team1
push ax
mov ax,7
push ax
call drawtext
mov ax,64
push ax
mov ax,158
push ax
mov ax,str_team2
push ax
mov ax,7
push ax
call drawtext
mov ax,24
push ax
mov ax,180
push ax
mov ax,str_keys
push ax
mov ax,10
push ax
call drawtext
cmp byte [hits+0x48],0
je st_title_down
mov word [menu_sel],0
st_title_down:
cmp byte [hits+0x50],0
je st_title_esc
mov word [menu_sel],1
st_title_esc:
cmp byte [hits+0x01],0
je st_title_enter
mov byte [quit_flag],1
st_title_enter:
cmp byte [hits+0x1C],0
je st_title_done
cmp word [menu_sel],0
jne st_title_exit
call newgame
jmp st_title_done
st_title_exit:
mov byte [quit_flag],1
st_title_done:
mov byte [hits+0x48],0
mov byte [hits+0x50],0
mov byte [hits+0x01],0
mov byte [hits+0x1C],0
pop ax
ret

;st_playing
;purpose: one frame of play (order: input, hero, enemies, collisions,
;         items, coins and flag, camera, clock, draw)
;         p = pause, esc = back to the title
;inputs: everything
;outputs: everything
;registers changed: none
st_playing:
cmp byte [hits+0x01],0
je st_playing_pause
mov word [game_state],0
call clearhits
call drawworld
ret
st_playing_pause:
cmp byte [hits+0x19],0
je st_playing_run
mov word [game_state],2
call clearhits
call drawworld
ret
st_playing_run:
;debug keys: T = time 5 seconds, C = coins 99
cmp byte [hits+0x14],0
je st_playing_nodebug1
mov word [time_left],5
mov byte [hits+0x14],0
st_playing_nodebug1:
cmp byte [hits+0x2E],0
je st_playing_nodebug2
mov word [coins],99
mov byte [hits+0x2E],0
st_playing_nodebug2:
call updatehero
cmp word [game_state],1
jne st_playing_draw
call updateenemies
call enemyvsenemy
call herovsenemies
call updateitems
call herovsitems
call herotouch
call updatecamera
cmp word [invuln_timer],0
je st_playing_clock
dec word [invuln_timer]
st_playing_clock:
cmp word [game_state],1
jne st_playing_draw
inc word [sec_ticks]
cmp word [sec_ticks],30
jb st_playing_draw
mov word [sec_ticks],0
dec word [time_left]
jnz st_playing_draw
push ax
mov ax,0
push ax
call killhero
pop ax
st_playing_draw:
call drawworld
ret

;st_paused
;purpose: frozen game with a box on top, p = resume, esc = title
;inputs: hits
;outputs: game_state
;registers changed: none
st_paused:
push ax
call drawworld
mov ax,72
push ax
mov ax,76
push ax
mov ax,176
push ax
mov ax,44
push ax
mov ax,0
push ax
mov ax,15
push ax
call drawbox
mov ax,136
push ax
mov ax,84
push ax
mov ax,str_paused
push ax
mov ax,14
push ax
call drawtext
mov ax,80
push ax
mov ax,102
push ax
mov ax,str_pausekeys
push ax
mov ax,15
push ax
call drawtext
cmp byte [hits+0x19],0
je st_paused_esc
mov word [game_state],1
st_paused_esc:
cmp byte [hits+0x01],0
je st_paused_done
mov word [game_state],0
st_paused_done:
mov byte [hits+0x19],0
mov byte [hits+0x01],0
pop ax
ret

;st_dying
;purpose: hero falls with gravity, no collision, about 1.5 seconds,
;         then one life less: life lost screen or game over
;inputs: hero, state_timer
;outputs: hero, lives, game_state
;registers changed: none
st_dying:
push ax
inc word [state_timer]
cmp word [state_timer],10
jb st_dying_draw
add word [hero_vy],0x0060
mov ax,hero_y
push ax
mov ax,hero_yf
push ax
push word [hero_vy]
call moveaxis
cmp word [state_timer],45
jb st_dying_draw
mov word [state_timer],0
dec word [lives]
mov word [game_state],4
cmp word [lives],0
jne st_dying_draw
mov word [game_state],7
call clearhits
st_dying_draw:
call drawworld
pop ax
ret

;st_lifelost
;purpose: black screen with WORLD 1-1 and lives for 2 seconds,
;         then the level starts again
;inputs: lives, state_timer
;outputs: game_state
;registers changed: none
st_lifelost:
push ax
mov ax,0
push ax
call clearbuffer
mov ax,124
push ax
mov ax,76
push ax
mov ax,str_world11
push ax
mov ax,15
push ax
call drawtext
mov ax,128
push ax
mov ax,98
push ax
mov ax,spr_hero_stand
push ax
mov ax,0
push ax
call drawsprite
mov ax,152
push ax
mov ax,102
push ax
mov ax,str_x
push ax
mov ax,15
push ax
call drawtext
mov ax,164
push ax
mov ax,102
push ax
push word [lives]
mov ax,0
push ax
mov ax,2
push ax
mov ax,15
push ax
call drawnumber
inc word [state_timer]
cmp word [state_timer],60
jb st_lifelost_done
call startlife
st_lifelost_done:
pop ax
ret

;st_winseq
;purpose: slide down the pole 2 pixels per frame, then hide for 1 second,
;         then time bonus (time left x 50) and the level complete screen
;inputs: hero, state_timer, time_left
;outputs: hero, score, time_bonus, game_state
;registers changed: none
st_winseq:
push ax
push dx
cmp byte [hero_hidden],0
jne st_winseq_wait
call heroheight
mov dx,144
sub dx,ax
add word [hero_y],2
cmp [hero_y],dx
jl st_winseq_draw
mov [hero_y],dx
mov byte [on_ground],1
mov byte [hero_hidden],1
mov word [state_timer],0
jmp st_winseq_draw
st_winseq_wait:
inc word [state_timer]
cmp word [state_timer],30
jb st_winseq_draw
mov ax,[time_left]
mov dx,50
mul dx
mov [time_bonus],ax
push ax
call addscore
mov word [game_state],6
call clearhits
st_winseq_draw:
call drawworld
pop dx
pop ax
ret

;st_levelcomplete
;purpose: LEVEL COMPLETE screen with time bonus and final score,
;         enter = title
;inputs: time_left, time_bonus, score
;outputs: game_state
;registers changed: none
st_levelcomplete:
push ax
mov ax,0
push ax
call clearbuffer
mov ax,104
push ax
mov ax,50
push ax
mov ax,str_complete
push ax
mov ax,14
push ax
call drawtext
mov ax,48
push ax
mov ax,80
push ax
mov ax,str_timeleft
push ax
mov ax,15
push ax
call drawtext
mov ax,136
push ax
mov ax,80
push ax
push word [time_left]
mov ax,0
push ax
mov ax,3
push ax
mov ax,15
push ax
call drawnumber
mov ax,168
push ax
mov ax,80
push ax
mov ax,str_x50
push ax
mov ax,15
push ax
call drawtext
mov ax,224
push ax
mov ax,80
push ax
push word [time_bonus]
mov ax,0
push ax
mov ax,5
push ax
mov ax,15
push ax
call drawnumber
mov ax,48
push ax
mov ax,100
push ax
mov ax,str_final
push ax
mov ax,15
push ax
call drawtext
mov ax,152
push ax
mov ax,100
push ax
push word [score_lo]
push word [score_hi]
mov ax,6
push ax
mov ax,15
push ax
call drawnumber
call pressenter
pop ax
ret

;st_gameover
;purpose: GAME OVER screen with the final score, enter = title
;inputs: score
;outputs: game_state
;registers changed: none
st_gameover:
push ax
mov ax,0
push ax
call clearbuffer
mov ax,124
push ax
mov ax,70
push ax
mov ax,str_gameover
push ax
mov ax,12
push ax
call drawtext
mov ax,72
push ax
mov ax,100
push ax
mov ax,str_final
push ax
mov ax,15
push ax
call drawtext
mov ax,176
push ax
mov ax,100
push ax
push word [score_lo]
push word [score_hi]
mov ax,6
push ax
mov ax,15
push ax
call drawnumber
call pressenter
pop ax
ret

;pressenter
;purpose: draw PRESS ENTER, go to the title when enter is pressed
;inputs: hits
;outputs: game_state
;registers changed: none
pressenter:
push ax
mov ax,116
push ax
mov ax,140
push ax
mov ax,str_enter
push ax
mov ax,7
push ax
call drawtext
cmp byte [hits+0x1C],0
je pressenter_done
mov word [game_state],0
mov word [menu_sel],0
call clearhits
pressenter_done:
pop ax
ret

;========================================
;main loop (module 1)
;========================================

;waitretrace
;purpose: wait for the start of the vertical retrace (port 3DAh, bit 3)
;         so the copy to the screen does not tear
;inputs: none
;outputs: none
;registers changed: none
waitretrace:
push ax
push dx
mov dx,0x03DA
waitretrace_end:
in al,dx
test al,8
jnz waitretrace_end
waitretrace_start:
in al,dx
test al,8
jz waitretrace_start
pop dx
pop ax
ret

start:
call allocbuffer
jnc start_memok
mov dx,nomem_msg
mov ah,0x09
int 0x21
mov ax,0x4c01
int 0x21
start_memok:
call getfont
call gfxmode
call hookints
mov ax,[tick_count]
mov [last_tick],ax

mainloop:
call waittick
mov bx,[game_state]
shl bx,1
call [state_table+bx]
call waitretrace
call showbuffer
inc word [frame_count]
cmp byte [quit_flag],0
je mainloop

call unhookints
call freebuffer
call textmode
mov ax,0x4c00
int 0x21
