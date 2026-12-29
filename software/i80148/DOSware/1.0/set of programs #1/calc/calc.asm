.org 0x000A4000
.text

start:
    ldi.dw ix, s_title
    call kprint
    ldi.dw ix, s_help
    call kprint
main_loop:
    ldi.dw ix, s_prompt
    call kprint
    call read_line
    ldi.dw ex2, 0xFFFFFFFF
    cmp ex1, ex2
    jmp.eq do_exit
    cmp ex1, r0
    jmp.eq do_exit
    ldi.dw ix, linebuf
    lod.b xl1, [ix]
    cmp.b xl1, 'q'
    jmp.eq do_exit
    cmp.b xl1, 'Q'
    jmp.eq do_exit
    call evaluate
    cmp ex2, r0
    jmp.ne eval_err
    ldi.dw ix, s_result
    call kprint
    call print_signed
    ldi.b xl7, 0x0A
    call kchar
    jmp main_loop
eval_err:
    ldi.dw ix, s_error
    call kprint
    jmp main_loop
do_exit:
    lod.dw a0, [0x0008280C]
    callr a0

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
wait_key:
    lod.b xl7, [0x0002000B]
    cmp.b xl7, 0
    jmp.eq wait_key
    ret

read_line:
    push ix
    push a1
    push a2
    ldi.dw ix, linebuf
    xor a1, a1
rl_loop:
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
    jmp.ls rl_loop
    cmp.b xl7, 0x7E
    jmp.gr rl_loop
    ldi.dw a2, 60
    cmp a1, a2
    jmp.ge rl_loop
    str.b xl7, [ix:a1]
    inc a1
    call kchar
    jmp rl_loop
rl_bs:
    cmp a1, r0
    jmp.eq rl_loop
    dec a1
    str.b r0, [ix:a1]
    ldi.b xl7, 0x08
    call kchar
    ldi.b xl7, 0x20
    call kchar
    ldi.b xl7, 0x08
    call kchar
    jmp rl_loop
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

get_number:
    push ix
    push ex3
    push ex4
    push ex5
    push a1
    ldi.dw ix, linebuf
    lod.dw a1, [pidx]
gn_skip:
    lod.b xl1, [ix:a1]
    cmp.b xl1, 0x20
    jmp.ne gn_sign
    inc a1
    jmp gn_skip
gn_sign:
    xor ex4, ex4
    cmp.b xl1, '-'
    jmp.ne gn_plus
    ldi.dw ex4, 1
    inc a1
    jmp gn_digits
gn_plus:
    cmp.b xl1, '+'
    jmp.ne gn_digits
    inc a1
gn_digits:
    xor ex3, ex3
    xor ex2, ex2
    ldi.dw ex5, 0x000000FF
gn_digit:
    lod.b xl1, [ix:a1]
    cmp.b xl1, '0'
    jmp.ls gn_done
    cmp.b xl1, '9'
    jmp.gr gn_done
    sub.b xl1, 0x30
    and ex1, ex5
    mul.dw ex3, 10
    add ex3, ex1
    inc a1
    inc ex2
    jmp gn_digit
gn_done:
    cmp ex2, r0
    jmp.eq gn_fail
    cmp ex4, r0
    jmp.eq gn_store
    xor ex1, ex1
    sub ex1, ex3
    copy ex3, ex1
gn_store:
    str.dw a1, [pidx]
    copy ex1, ex3
    xor ex2, ex2
    jmp gn_end
gn_fail:
    ldi.dw ex2, 1
gn_end:
    pop a1
    pop ex5
    pop ex4
    pop ex3
    pop ix
    ret

get_op:
    push ix
    push a1
    ldi.dw ix, linebuf
    lod.dw a1, [pidx]
go_skip:
    lod.b xl1, [ix:a1]
    cmp.b xl1, 0x20
    jmp.ne go_ret
    inc a1
    jmp go_skip
go_ret:
    cmp.b xl1, 0
    jmp.eq go_end
    inc a1
go_end:
    str.dw a1, [pidx]
    pop a1
    pop ix
    ret

evaluate:
    push ex3
    push ex4
    str.dw r0, [pidx]
    str.dw r0, [acc]
    call get_number
    cmp ex2, r0
    jmp.ne ev_fail
    str.dw ex1, [cur]
ev_loop:
    call get_op
    str.b xl1, [opch]
    cmp.b xl1, 0
    jmp.eq ev_finish
    call get_number
    cmp ex2, r0
    jmp.ne ev_fail
    lod.b xl2, [opch]
    cmp.b xl2, '+'
    jmp.eq ev_add
    cmp.b xl2, '-'
    jmp.eq ev_sub
    cmp.b xl2, '*'
    jmp.eq ev_mul
    cmp.b xl2, '/'
    jmp.eq ev_div
    cmp.b xl2, '%'
    jmp.eq ev_mod
    jmp ev_fail
ev_add:
    lod.dw ex3, [acc]
    lod.dw ex4, [cur]
    add ex3, ex4
    str.dw ex3, [acc]
    str.dw ex1, [cur]
    jmp ev_loop
ev_sub:
    lod.dw ex3, [acc]
    lod.dw ex4, [cur]
    add ex3, ex4
    str.dw ex3, [acc]
    xor ex3, ex3
    sub ex3, ex1
    str.dw ex3, [cur]
    jmp ev_loop
ev_mul:
    lod.dw ex3, [cur]
    imul ex3, ex1
    str.dw ex3, [cur]
    jmp ev_loop
ev_div:
    cmp ex1, r0
    jmp.eq ev_fail
    lod.dw ex3, [cur]
    idiv ex3, ex1
    str.dw ex3, [cur]
    jmp ev_loop
ev_mod:
    cmp ex1, r0
    jmp.eq ev_fail
    lod.dw ex3, [cur]
    irem ex3, ex1
    str.dw ex3, [cur]
    jmp ev_loop
ev_finish:
    lod.dw ex1, [acc]
    lod.dw ex3, [cur]
    add ex1, ex3
    xor ex2, ex2
    jmp ev_end
ev_fail:
    ldi.dw ex2, 1
ev_end:
    pop ex4
    pop ex3
    ret

print_signed:
    push ex1
    push ex2
    push ex3
    push ex4
    push ex5
    icmp ex1, r0
    jmp.ge ps_pos
    ldi.b xl7, '-'
    call kchar
    xor ex2, ex2
    sub ex2, ex1
    copy ex1, ex2
ps_pos:
    xor ex4, ex4
    copy ex3, ex1
ps_l:
    copy ex2, ex3
    div.dw ex3, 10
    rem.dw ex2, 10
    copy ex5, ex2
    add.b xl5, 0x30
    push xl5
    inc ex4
    cmp.dw ex3, 0
    jmp.nz ps_l
ps_out:
    dec ex4
    pop xl5
    copy xl7, xl5
    call kchar
    cmp ex4, r0
    jmp.nz ps_out
    pop ex5
    pop ex4
    pop ex3
    pop ex2
    pop ex1
    ret

.data
linebuf:  .resb 64
pidx:     .dd 0
acc:      .dd 0
cur:      .dd 0
opch:     .db 0
s_title:  .db 0x0A, "48-DOS Calculator", 0x0A, 0
s_help:   .db "Operators: + - * / %   Empty line or 'q' = exit", 0x0A, 0
s_prompt: .db "> ", 0
s_result: .db "= ", 0
s_error:  .db "Error: bad expression or division by zero", 0x0A, 0