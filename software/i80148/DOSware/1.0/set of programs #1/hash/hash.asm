.org 0x000A4000
.text

start:
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    ldi.dw ix, s_title
    call kprint
    ldi.dw ix, s_hint
    call kprint
loop:
    ldi.dw ix, s_prompt
    call kprint
    call read_line
    ldi.dw ex2, 0xFFFFFFFF
    cmp ex1, ex2
    jmp.eq done
    cmp ex1, r0
    jmp.eq done
    ldi.dw ix, linebuf
    call djb2
    str.dw ex1, [val]
    ldi.dw ix, s_res
    call kprint
    lod.dw ex1, [val]
    call print_hex8
    ldi.b xl7, 0x0A
    call kchar
    jmp loop
done:
    ldi.b xl1, 0x07
    str.b xl1, [0x0002001B]
    lod.dw a0, [0x0008280C]
    callr a0

djb2:                               ; IX = строка -> EX1 = hash
    push ex2
    push ex3
    ldi.dw ex1, 5381
    ldi.dw ex3, 0x000000FF
h_l:
    lod.b xl2, [ix]
    cmp.b xl2, 0
    jmp.eq h_end
    and ex2, ex3
    mul.dw ex1, 33
    add ex1, ex2
    inc ix
    jmp h_l
h_end:
    pop ex3
    pop ex2
    ret

read_line:                          ; EX1 = длина, -1 = Esc
    push ix
    push a1
    push a2
    ldi.dw ix, linebuf
    xor a1, a1
rl_l:
    call wait_key
    cmp.b xl7, 0x0D
    jmp.eq rl_done
    cmp.b xl7, 0x1B
    jmp.eq rl_esc
    cmp.b xl7, 0x08
    jmp.eq rl_bs
    cmp.b xl7, 0x7F
    jmp.eq rl_bs
    cmp.b xl7, 0x20
    jmp.ls rl_l
    cmp.b xl7, 0x7E
    jmp.gr rl_l
    ldi.dw a2, 60
    cmp a1, a2
    jmp.ge rl_l
    str.b xl7, [ix:a1]
    inc a1
    call kchar
    jmp rl_l
rl_bs:
    cmp a1, r0
    jmp.eq rl_l
    dec a1
    str.b r0, [ix:a1]
    ldi.b xl7, 0x08
    call kchar
    ldi.b xl7, 0x20
    call kchar
    ldi.b xl7, 0x08
    call kchar
    jmp rl_l
rl_done:
    str.b r0, [ix:a1]
    ldi.b xl7, 0x0A
    call kchar
    copy ex1, a1
    jmp rl_end
rl_esc:
    ldi.dw ex1, 0xFFFFFFFF
rl_end:
    pop a2
    pop a1
    pop ix
    ret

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
linebuf: .resb 64
val:     .dd 0
s_title: .db 0x0A, " djb2 hash", 0x0A, 0
s_hint:  .db " Empty line or Esc = exit", 0x0A, 0x0A, 0
s_prompt:.db "> ", 0
s_res:   .db "hash = 0x", 0