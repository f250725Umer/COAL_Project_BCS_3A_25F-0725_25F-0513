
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
