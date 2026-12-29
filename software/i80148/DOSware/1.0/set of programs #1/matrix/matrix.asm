.org 0x000A4000
.text

start:
    ldi.b xl1, 0x03
    str.b xl1, [0x00020019]
    ldi.b xl1, 0x05
    str.b xl1, [0x00020019]
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    ldi.dw ix, heads
    xor a5, a5
init_l:
    lod.b xl1, [0x00020080]
    ldi.b xl2, 25
    rem xl1, xl2
    str.b xl1, [ix:a5]
    inc a5
    ldi.dw ex1, 80
    cmp a5, ex1
    jmp.ls init_l

frame:
    xor a5, a5
col_loop:
    ldi.dw ix, heads
    xor ex1, ex1
    lod.b xl1, [ix:a5]
    copy a6, ex1
    copy a7, a6
    lod.b xl1, [0x00020080]
    ldi.b xl2, 0x5E
    rem xl1, xl2
    add.b xl1, 0x21
    ldi.b xl2, 0x0F
    call put_cell
    copy ex4, a7
    add.dw ex4, 24
    ldi.dw ex5, 25
    rem ex4, ex5
    copy a6, ex4
    xor xl1, xl1
    ldi.b xl2, 0x0A
    call put_cell
    copy ex4, a7
    add.dw ex4, 23
    ldi.dw ex5, 25
    rem ex4, ex5
    copy a6, ex4
    xor xl1, xl1
    ldi.b xl2, 0x02
    call put_cell
    copy ex4, a7
    add.dw ex4, 19
    ldi.dw ex5, 25
    rem ex4, ex5
    copy a6, ex4
    ldi.b xl1, 0x20
    xor xl2, xl2
    call put_cell
    copy ex4, a7
    inc ex4
    ldi.dw ex5, 25
    rem ex4, ex5
    ldi.dw ix, heads
    str.b xl4, [ix:a5]
    inc a5
    ldi.dw ex1, 80
    cmp a5, ex1
    jmp.ls col_loop
    ldi.dw ex1, 2000
    str.dw ex1, [0x00020031]
delay_l:
    lod.dw ex1, [0x00020031]
    cmp.dw ex1, 1900
    jmp.gr delay_l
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
    lod.dw a0, [0x0008280C]
    callr a0

put_cell:
    push ex3
    push ex4
    push ex5
    copy ex3, a5
    copy ex4, a6
    ldi.dw ex5, 80
    mul ex4, ex5
    add ex4, ex3
    lsl ex4, 1
    ldi.dw ix, 0x00050000
    add ix, ex4
    cmp.b xl1, 0
    jmp.eq pc_attr
    str.b xl1, [ix]
pc_attr:
    str.b xl2, [ix+1]
    pop ex5
    pop ex4
    pop ex3
    ret

.data
heads: .resb 80