.org 0x000A4000
.text

start:
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    ldi.dw ix, s_title
    call kprint
    ldi.dw ix, s_hint
    call kprint
    ldi.dw ix, tune
play_l:
    xor ex1, ex1
    lod.w x1, [ix]
    cmp.w x1, 0
    jmp.eq done
    str.w x1, [0x000200B0]          ; PSG_TONE0
    inc ix
    inc ix
    xor ex2, ex2
    lod.w x2, [ix]
    inc ix
    inc ix
    ldi.b xl1, 10
    str.b xl1, [0x000200B8]         ; VOL0
    ldi.b xl1, 1
    str.b xl1, [0x000200B7]         ; MIXER: tone ch0 on
    copy ex1, ex2
    call delay_ms
    xor xl1, xl1
    str.b xl1, [0x000200B7]
    str.b xl1, [0x000200B8]
    ldi.dw ex1, 25
    call delay_ms
    lod.b xl7, [0x0002000B]
    cmp.b xl7, 0
    jmp.eq play_l
done:
    xor xl1, xl1
    str.b xl1, [0x000200B7]
    str.b xl1, [0x000200B8]
    ldi.dw ix, s_done
    call kprint
    call wait_key
    ldi.b xl1, 0x07
    str.b xl1, [0x0002001B]
    lod.dw a0, [0x0008280C]
    callr a0

delay_ms:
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

.data
s_title: .db 0x0A, " PSG melody - Ode to Joy", 0x0A, 0
s_hint:  .db " Any key stops.", 0x0A, 0x0A, 0
s_done:  .db 0x0A, " Done. Press any key.", 0x0A, 0
tune:
.dw 67,300, 67,300, 63,300, 56,300
.dw 56,300, 63,300, 67,300, 75,300
.dw 84,300, 84,300, 75,300, 67,300
.dw 67,450, 75,150, 75,600
.dw 0,0