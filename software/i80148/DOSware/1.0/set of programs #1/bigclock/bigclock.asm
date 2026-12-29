.org 0x000A4000
.text

start:
    ldi.b xl1, 0x03
    str.b xl1, [0x00020019]         ; cursor off
    ldi.b xl1, 0x05
    str.b xl1, [0x00020019]         ; scroll off
    lod.dw a0, [0x00082858]         ; get_res
    callr a0
    str.dw ex1, [cols]
    sub.dw ex1, 27
    lsr ex1, 1
    str.dw ex1, [x0]
    copy ex1, ex2
    sub.dw ex1, 7
    lsr ex1, 1
    sub.dw ex1, 2
    str.dw ex1, [y0]
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
frame:
    call read_rtc
    call clear_block
    call draw_digits
    call draw_colon
    call draw_info
    ldi.dw ex1, 250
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

read_rtc:
    push ex1
    push ex2
    push ex3
    push ix
    xor ex1, ex1
    lod.b xl1, [0x00020022]
    str.dw ex1, [hh]
    xor ex1, ex1
    lod.b xl1, [0x00020021]
    str.dw ex1, [mm]
    xor ex1, ex1
    lod.b xl1, [0x00020020]
    str.dw ex1, [ss]
    ldi.dw ix, dg
    ldi.dw ex2, 10
    lod.dw ex1, [hh]
    copy ex3, ex1
    div ex3, ex2
    str.dw ex3, [ix]
    rem ex1, ex2
    str.dw ex1, [ix+4]
    lod.dw ex1, [mm]
    copy ex3, ex1
    div ex3, ex2
    str.dw ex3, [ix+8]
    rem ex1, ex2
    str.dw ex1, [ix+12]
    pop ix
    pop ex3
    pop ex2
    pop ex1
    ret

clear_block:
    push ex1
    push ex3
    push ex4
    push a5
    push a6
    xor a5, a5
cb_row:
    xor a6, a6
cb_col:
    lod.dw ex3, [x0]
    add ex3, a6
    lod.dw ex4, [y0]
    add ex4, a5
    ldi.b xl1, 0x20
    xor xl2, xl2
    call put_cell
    inc a6
    ldi.dw ex1, 27
    cmp a6, ex1
    jmp.ls cb_col
    inc a5
    ldi.dw ex1, 7
    cmp a5, ex1
    jmp.ls cb_row
    pop a6
    pop a5
    pop ex4
    pop ex3
    pop ex1
    ret

draw_digits:
    push ex1
    push ex3
    push ex4
    push ex5
    push ex6
    push ex7
    push ix
    push a4
    push a5
    push a6
    xor a4, a4
dd_digit:
    ldi.dw ix, doff
    lod.dw ex6, [ix:a4]
    lod.dw ex7, [x0]
    add ex7, ex6
    ldi.dw ix, dg
    lod.dw ex6, [ix:a4]
    mul.dw ex6, 35
    ldi.dw ix, font
    add ix, ex6
    xor a5, a5
dd_row:
    xor a6, a6
dd_col:
    lod.b xl1, [ix:a6]
    cmp.b xl1, '#'
    jmp.ne dd_skip
    copy ex3, ex7
    add ex3, a6
    lod.dw ex4, [y0]
    add ex4, a5
    ldi.b xl2, 0x0B
    call put_cell
dd_skip:
    inc a6
    ldi.dw ex1, 5
    cmp a6, ex1
    jmp.ls dd_col
    add.dw ix, 5
    inc a5
    ldi.dw ex1, 7
    cmp a5, ex1
    jmp.ls dd_row
    add.dw a4, 4
    ldi.dw ex1, 16
    cmp a4, ex1
    jmp.ls dd_digit
    pop a6
    pop a5
    pop a4
    pop ix
    pop ex7
    pop ex6
    pop ex5
    pop ex4
    pop ex3
    pop ex1
    ret

draw_colon:
    push ex1
    push ex3
    push ex4
    lod.dw ex1, [ss]
    rem.dw ex1, 2
    cmp ex1, r0
    jmp.ne dc_done
    lod.dw ex3, [x0]
    add.dw ex3, 13
    lod.dw ex4, [y0]
    add.dw ex4, 2
    ldi.b xl1, '#'
    ldi.b xl2, 0x0E
    call put_cell
    lod.dw ex3, [x0]
    add.dw ex3, 13
    lod.dw ex4, [y0]
    add.dw ex4, 4
    ldi.b xl1, '#'
    ldi.b xl2, 0x0E
    call put_cell
dc_done:
    pop ex4
    pop ex3
    pop ex1
    ret

draw_info:
    push ex1
    push ex2
    push ix
    lod.dw ex1, [cols]
    sub.dw ex1, 24
    lsr ex1, 1
    lod.dw ex2, [y0]
    add.dw ex2, 8
    lod.dw a0, [0x00082854]         ; set_pos
    callr a0
    ldi.b xl2, 0x0F
    str.b xl2, [0x0002001B]
    xor ex1, ex1
    lod.b xl1, [0x00020023]
    call print_2d
    ldi.b xl7, '.'
    call kchar
    xor ex1, ex1
    lod.b xl1, [0x00020024]
    call print_2d
    ldi.b xl7, '.'
    call kchar
    xor ex1, ex1
    lod.b xl1, [0x00020025]
    add.dw ex1, 2000
    call print_udw
    ldi.b xl7, ' '
    call kchar
    xor ex1, ex1
    lod.b xl1, [0x00020026]         ; RTC_WEEKDAY
    ldi.dw ex2, 7
    cmp ex1, ex2
    jmp.ls di_wd
    xor ex1, ex1
di_wd:
    lsl ex1, 2
    ldi.dw ix, wdays
    add ix, ex1
    call kprint
    ldi.b xl7, ' '
    call kchar
    ldi.b xl7, ' '
    call kchar
    lod.dw ex1, [hh]
    call print_2d
    ldi.b xl7, ':'
    call kchar
    lod.dw ex1, [mm]
    call print_2d
    ldi.b xl7, ':'
    call kchar
    lod.dw ex1, [ss]
    call print_2d
    pop ix
    pop ex2
    pop ex1
    ret

; ---- helpers ----
put_cell:                           ; EX3=x EX4=y XL1=char XL2=attr
    push ix
    push ex3
    push ex4
    push ex5
    lod.dw ex5, [cols]
    mul ex4, ex5
    add ex4, ex3
    lsl ex4, 1
    ldi.dw ix, 0x00050000
    add ix, ex4
    str.b xl1, [ix]
    str.b xl2, [ix+1]
    pop ex5
    pop ex4
    pop ex3
    pop ix
    ret
delay_ms:                           ; EX1 = ms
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
kprint:
    push a0
    lod.dw a0, [0x00082814]
    callr a0
    pop a0
    ret
kchar:
    push a0
    lod.dw a0, [0x0008281C]
    callr a0
    pop a0
    ret
print_udw:
    push ex1
    push ex2
    push ex3
    push ex4
    push ex5
    xor ex4, ex4
    copy ex3, ex1
pu_l:
    copy ex2, ex3
    div.dw ex3, 10
    rem.dw ex2, 10
    copy ex5, ex2
    add.b xl5, 0x30
    push xl5
    inc ex4
    cmp.dw ex3, 0
    jmp.nz pu_l
pu_o:
    dec ex4
    pop xl5
    copy xl7, xl5
    call kchar
    cmp ex4, r0
    jmp.nz pu_o
    pop ex5
    pop ex4
    pop ex3
    pop ex2
    pop ex1
    ret
print_2d:
    push ex1
    push ex2
    push ex3
    copy ex2, ex1
    ldi.dw ex3, 10
    copy ex1, ex2
    div ex1, ex3
    add.b xl1, 0x30
    copy xl7, xl1
    call kchar
    copy ex1, ex2
    rem ex1, ex3
    add.b xl1, 0x30
    copy xl7, xl1
    call kchar
    pop ex3
    pop ex2
    pop ex1
    ret

.data
cols: .dd 0
x0:   .dd 0
y0:   .dd 0
hh:   .dd 0
mm:   .dd 0
ss:   .dd 0
dg:   .dd 0, 0, 0, 0
doff: .dd 0, 6, 16, 22
wdays: .db "Sun",0, "Mon",0, "Tue",0, "Wed",0, "Thu",0, "Fri",0, "Sat",0
font:
.db " ### ", "#   #", "#   #", "#   #", "#   #", "#   #", " ### "
.db "  #  ", " ##  ", "  #  ", "  #  ", "  #  ", "  #  ", " ### "
.db " ### ", "#   #", "    #", "   # ", "  #  ", " #   ", "#####"
.db "#### ", "    #", "    #", " ### ", "    #", "    #", "#### "
.db "   # ", "  ## ", " # # ", "#  # ", "#####", "   # ", "   # "
.db "#####", "#    ", "#    ", "#### ", "    #", "    #", "#### "
.db " ### ", "#   #", "#    ", "#### ", "#   #", "#   #", " ### "
.db "#####", "    #", "   # ", "  #  ", " #   ", " #   ", " #   "
.db " ### ", "#   #", "#   #", " ### ", "#   #", "#   #", " ### "
.db " ### ", "#   #", "#   #", " ####", "    #", "#   #", " ### "