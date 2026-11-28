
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
