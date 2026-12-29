.org 0x000A4000
.text
start:
    ldi.dw ix, msg
    lod.dw a0, [0x00082814]     ; print_string
    callr a0
    ldi.dw ix, msg2
    lod.dw a0, [0x00082814]
    callr a0
wait:
    lod.b xl7, [0x0002000B]     ; KBD_ASCII
    cmp.b xl7, 0
    jmp.eq wait
    lod.dw a0, [0x0008280C]     ; end_task
    callr a0
.data
msg:  .db 0x0A, "Hello world from 48-DOS!", 0x0A, 0
msg2: .db "Press any key to exit...", 0x0A, 0