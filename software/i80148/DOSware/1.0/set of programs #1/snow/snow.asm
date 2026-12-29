.org 0x000A4000
.text

start:
    call pick_scheme
    ldi.b xl1, 0x03
    str.b xl1, [0x00020019]         ; cursor off
    ldi.b xl1, 0x05
    str.b xl1, [0x00020019]         ; scroll off
    lod.b xl2, [cur_bg]
    str.b xl2, [0x0002001B]
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]         ; clear
    lod.dw ex1, [0x00020028]
    str.dw ex1, [0x00020081]        ; reseed RNG
    call init_snow
frame:
    call render_frame
    ldi.dw ex1, 40
    call delay_ms
    lod.b xl7, [0x0002000B]
    cmp.b xl7, 0
    jmp.eq frame
    ldi.b xl1, 0x07
    str.b xl1, [0x0002001B]
    ldi.b xl1, 0x04
    str.b xl1, [0x00020019]
    ldi.b xl1, 0x02
    str.b xl1, [0x00020019]
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    lod.dw a0, [0x0008280C]         ; end_task
    callr a0

pick_scheme:
    push ex1
    push ex3
    push ix
    xor ex3, ex3
    lod.b xl1, [0x00082640]
    cmp.b xl1, 2
    jmp.ls ps_apply
    lod.dw ix, [0x00082608]
    lod.b xl1, [ix]
    cmp.b xl1, '-'
    jmp.ne ps_apply
    lod.b xl1, [ix+1]
    cmp.b xl1, 'A'
    jmp.ls ps_chk
    cmp.b xl1, 'Z'
    jmp.gr ps_chk
    add.b xl1, 0x20
ps_chk:
    cmp.b xl1, 'w'
    jmp.eq ps_apply
    cmp.b xl1, 'b'
    jmp.ne ps_1
    ldi.dw ex3, 1
    jmp ps_apply
ps_1:
    cmp.b xl1, 'g'
    jmp.ne ps_2
    ldi.dw ex3, 2
    jmp ps_apply
ps_2:
    cmp.b xl1, 'p'
    jmp.ne ps_3
    ldi.dw ex3, 3
    jmp ps_apply
ps_3:
    cmp.b xl1, 'n'
    jmp.ne ps_apply
    ldi.dw ex3, 4
ps_apply:
    lsl ex3, 2
    ldi.dw ix, schemes
    add ix, ex3
    lod.b xl1, [ix]
    str.b xl1, [cur_flake]
    lod.b xl1, [ix+1]
    str.b xl1, [cur_trail]
    lod.b xl1, [ix+2]
    str.b xl1, [cur_bg]
    pop ix
    pop ex3
    pop ex1
    ret

init_snow:
    push ex1
    push ex2
    push ex3
    lod.dw a0, [0x00082858]         ; get_res
    callr a0
    ldi.dw ex3, 256                 ; MAX_COLS
    cmp ex1, ex3
    jmp.ls is_c_ok
    copy ex1, ex3
is_c_ok:
    str.dw ex1, [cols]
    ldi.dw ex3, 128                 ; MAX_ROWS
    cmp ex2, ex3
    jmp.ls is_r_ok
    copy ex2, ex3
is_r_ok:
    str.dw ex2, [rows]
    xor ex1, ex1
is_loop:
    call spawn
    inc ex1
    ldi.dw ex2, 100                 ; MAX_FLAKES
    cmp ex1, ex2
    jmp.ls is_loop
    pop ex3
    pop ex2
    pop ex1
    ret

spawn:
    push ex1
    push ex2
    push ex3
    push a7
    mul.dw ex1, 24
    ldi.dw a7, flakes
    add a7, ex1
    xor ex1, ex1
    lod.dw ex2, [cols]
    dec ex2
    call rnd_range
    str.dw ex1, [a7]
    xor ex1, ex1
    ldi.dw ex2, 5
    call rnd_range
    xor ex2, ex2
    sub ex2, ex1
    str.dw ex2, [a7+4]
    ldi.dw ex1, 1
    ldi.dw ex2, 3
    call rnd_range
    str.dw ex1, [a7+8]
    xor ex1, ex1
    ldi.dw ex2, 2
    call rnd_range
    dec ex1
    str.dw ex1, [a7+12]
    str.dw r0, [a7+16]
    xor ex1, ex1
    ldi.dw ex2, 3
    call rnd_range
    ldi.dw ex3, symbols
    add ex3, ex1
    lod.b xl1, [ex3]
    str.b xl1, [a7+20]
    ; active = 1
    ldi.b xl1, 1
    str.b xl1, [a7+21]
    pop a7
    pop ex3
    pop ex2
    pop ex1
    ret

render_frame:
    push ex1
    push ex2
    push ex3
    push ex4
    push ex5
    push a6
    push a7
    xor a6, a6
    ldi.dw a7, flakes
rf_loop:
    lod.b xl1, [a7+21]
    cmp.b xl1, 0
    jmp.eq rf_next
    lod.dw ex1, [a7+16]
    inc ex1
    str.dw ex1, [a7+16]
    lod.dw ex2, [a7+8]
    cmp ex1, ex2
    jmp.ls rf_next
    str.dw r0, [a7+16]
    lod.dw ex3, [a7]
    lod.dw ex4, [a7+4]
    ldi.b xl1, 0x20
    lod.b xl2, [cur_bg]
    call put_cell
    lod.dw ex4, [a7+4]
    inc ex4
    str.dw ex4, [a7+4]
    lod.dw ex3, [a7]
    lod.dw ex5, [a7+12]
    add ex3, ex5
    str.dw ex3, [a7]
    xor ex1, ex1
    ldi.dw ex2, 10
    call rnd_range
    cmp ex1, r0
    jmp.ne rf_clamp
    xor ex1, ex1
    ldi.dw ex2, 2
    call rnd_range
    dec ex1
    str.dw ex1, [a7+12]
rf_clamp:
    lod.dw ex3, [a7]
    copy ex5, ex3
    lsr ex5, 31
    cmp ex5, r0
    jmp.eq rf_clamp_hi
    xor ex3, ex3                    ; x < 0 -> 0
    str.dw ex3, [a7]
    jmp rf_respawn
rf_clamp_hi:
    lod.dw ex5, [cols]
    cmp ex3, ex5
    jmp.ls rf_respawn
    dec ex5                         ; x >= cols -> cols-1
    str.dw ex5, [a7]
rf_respawn:
    lod.dw ex4, [a7+4]
    lod.dw ex5, [rows]
    cmp ex4, ex5
    jmp.le rf_draw
    copy ex1, a6                    ; y > rows -> respawn
    call spawn
    jmp rf_next
rf_draw:
    lod.dw ex3, [a7]
    lod.dw ex4, [a7+4]
    lod.b xl1, [a7+20]
    lod.b xl2, [cur_flake]
    call put_cell
rf_next:
    add.dw a7, 24
    inc a6
    ldi.dw ex1, 100
    cmp a6, ex1
    jmp.ls rf_loop
    pop a7
    pop a6
    pop ex5
    pop ex4
    pop ex3
    pop ex2
    pop ex1
    ret
put_cell:
    push ex5
    push ex6
    push ix
    copy ex5, ex4                   ; y < 0 ?
    lsr ex5, 31
    cmp ex5, r0
    jmp.ne pc_done
    copy ex5, ex3                   ; x < 0 ?
    lsr ex5, 31
    cmp ex5, r0
    jmp.ne pc_done
    lod.dw ex5, [rows]
    cmp ex4, ex5
    jmp.ge pc_done
    lod.dw ex5, [cols]
    cmp ex3, ex5
    jmp.ge pc_done
    lod.dw ex5, [cols]
    copy ex6, ex4
    mul ex6, ex5
    add ex6, ex3
    lsl ex6, 1
    ldi.dw ix, 0x00050000
    add ix, ex6
    str.b xl1, [ix]
    str.b xl2, [ix+1]
pc_done:
    pop ix
    pop ex6
    pop ex5
    ret

rnd_range:
    push ex3
    push ex4
    copy ex3, ex1
    copy ex4, ex2
    sub ex4, ex3
    inc ex4
    lod.dw ex1, [0x00020080]
    rem ex1, ex4
    add ex1, ex3
    pop ex4
    pop ex3
    ret

delay_ms:                           ; EX1 = мс
    push ex1
    push ex2
    cmp ex1, r0
    jmp.eq dm_done
    copy ex2, ex1
    lsl ex1, 1
    str.dw ex1, [0x00020031]
dm_l:
    lod.dw ex1, [0x00020031]
    cmp ex1, ex2
    jmp.gr dm_l
dm_done:
    pop ex2
    pop ex1
    ret

.data
cols:      .dd 0
rows:      .dd 0
cur_flake: .db 0
cur_trail: .db 0
cur_bg:    .db 0
symbols:   .db "*.o+"
; flake, trail, bg, padding
schemes:
    .db 0x0F, 0x07, 0x00, 0         ; white
    .db 0x0B, 0x03, 0x00, 0         ; blue
    .db 0x0E, 0x06, 0x00, 0         ; gold
    .db 0x0D, 0x05, 0x00, 0         ; pink
    .db 0x0F, 0x0F, 0x01, 0         ; night
flakes:    .resb 2400               ; 100 * 24