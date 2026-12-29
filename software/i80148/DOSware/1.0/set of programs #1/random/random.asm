.org 0x000A4000
.text

start:
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    lod.dw ex1, [0x00020028]
    str.dw ex1, [0x00020081]
    ldi.dw ix, s_title
    call kprint
    ldi.dw ix, s_hint
    call kprint
loop:
    ldi.dw ex1, 0
    ldi.dw ex2, 6
    lod.dw a0, [0x00082854]
    callr a0
    ldi.b xl2, 0x0F
    str.b xl2, [0x0002001B]
    ldi.b xl7, 0x20
    ldi.b xl6, 40
    call kchars
    ldi.dw ex1, 0
    ldi.dw ex2, 6
    lod.dw a0, [0x00082854]
    callr a0
    lod.dw ex1, [0x00020080]        ; RNG_RAND
    str.dw ex1, [val]
    call print_udw
    ldi.dw ix, s_hex
    call kprint
    lod.dw ex1, [val]
    call print_hex8
    call wait_key
    cmp.b xl7, 0x1B
    jmp.ne loop
    ldi.b xl1, 0x07
    str.b xl1, [0x0002001B]
    lod.dw a0, [0x0008280C]
    callr a0

wait_key:
    lod.b xl7, [0x0002000B]
    cmp.b xl7, 0
    jmp.eq wait_key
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
kchars:                             ; XL7=char XL6=count
    push a0
    lod.dw a0, [0x00082820]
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
print_hex8:
    push ex1
    push ex2
    push ex4
    copy ex4, ex1
    ldi.dw ex2, 8
ph_l:
    push ex2
    copy ex2, ex4
    lsr ex2, 28
    rol ex4, 4
    cmp.b xl2, 10
    jmp.ge ph_letter
    add.b xl2, 0x30
    jmp ph_out
ph_letter:
    add.b xl2, 0x37
ph_out:
    copy xl7, xl2
    call kchar
    pop ex2
    dec ex2
    jmp.nz ph_l
    pop ex4
    pop ex2
    pop ex1
    ret

.data
val:     .dd 0
s_title: .db 0x0A, " Hardware RNG", 0x0A, 0
s_hint:  .db " Any key = next, Esc = exit", 0x0A, 0x0A, 0
s_hex:   .db "   0x", 0