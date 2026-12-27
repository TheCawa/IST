.org 0x00082000

.TEXT
main:
    xor bp, bp
    ldi.b xl1, 0x00
    str.b xl1, [0x0002001A]
    lod.dw ex1, [0x0002000C]
    cmp.dw ex1, 0x00100000
    jmp.ls outofmem

    ldi.dw ix, kernelsys
    xor ex1, ex1
    xor ex2, ex2
    ldi.dw iy, 0x00082800
    lod.dw a7, [0x00060034]
    callr a7
    cmp.b xl7, 0x01
    jmp.eq krnlnf_en
    jmp.gr error_en

    ldi.dw ix, shellsys
    xor ex1, ex1
    xor ex2, ex2
    ldi.dw iy, 0x00092800
    lod.dw a7, [0x00060034]
    callr a7
    cmp.b xl7, 0x01
    jmp.eq shnf_en
    jmp.gr error_en
    jma 0x00082800

shnf_en:
    ldi.dw ix, shnf
    call print
    halt

krnlnf_en:
    ldi.dw ix, krnlnf
    call print
    halt

error_en:
    ldi.dw ix, error
    call print
    halt

outofmem:
    ldi.dw ix, oomem
    call print
    halt

print:
    push fl
    push ex1
print_l:
    lod.b xl1, [ix]
    inc ix
    cmp xl1, r0
    jmp.eq print_end
    str.b xl1, [0x00020018]
    jmp print_l
print_end:
    pop ex1
    pop fl
    ret

.DATA
buffer: .db 0, 0, 0, 0
shnf: .db 10, "File 'setup.sys' not found!", 10, "Error code: 001 (0x01)", 0
shellsys: .db "setup.sys", 0
krnlnf: .db 10, "File 'kernel.sys' not found!", 10, "Error code: 001 (0x01)", 0
kernelsys: .db "kernel.sys", 0
error: .db 10, "Cant load 48-DOS", 10, "Error code: >001", 0
oomem: .db 10, "Not enough memory!", 10, "Requires at least 1 MB of installed RAM", 0