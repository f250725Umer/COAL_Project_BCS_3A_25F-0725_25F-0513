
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
