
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
