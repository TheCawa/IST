.org 0x00082800

init:
    jmp main
    nop
    nop

    ; functions
    run_task: .dd run_app
    end_task: .dd end_app
    load_file: .dd ld_file
    print_string: .dd prnt_str
    read_string: .dd 0x00000000
    print_char: .dd prnt_char
    print_chars: .dd prnt_chars
    rdchar_echo: .dd 0x00000000
    change_dir: .dd cmd_cd
    current_path: .dd cur_paths
    create_file: .dd crt_file
    delete_file: .dd rm_file
    delete_dir: .dd del_dir
    rename_file: .dd ren_file
    check_mem: .dd get_availmem
    cpy_file: .dd copy_file
    rep_file: .dd 0x00000000
    update_file: .dd upd_file
    create_dir: .dd make_dir
    set_pos: .dd st_pos
    get_res: .dd gt_res
    chk_uptime: .dd check_uptime
    call_resolver: .dd resolver
    change_disk: .dd resolver_chkdisk
    dir_list: .dd dirls
    cmp_str: .dd str_cmp
    rename_dir: .dd ren_dir
    expand_file: .dd exp_file
    shrink_file: .dd shr_file
    set_attr: .dd st_attr
    rm_attr: .dd cl_attr
    malloc: .dd mem_alloc
    mfree: .dd mem_free

main:
    xor ix, ix
    ldi.dw ix, 0x00082000
    ldi.dw ex1, 2048
var_l:
    str.b r0, [ix]
    inc ix
    dec ex1
    jmp.nz var_l
    lod.dw ex1, [0x00020028]
    str.dw ex1, [0x00082660]
    lod.dw ex1, [0x00020116]
    str.b xl1, [0x00082642]
    ldi.dw ix, 0x000A2800
    str.dw ix, [0x00082664]

charmap_0x1F:
    ldi.dw ix, c816_00
    ldi.dw iy, 0x0001F000
    xor a0, a0
    ldi.dw ex2, 512

charmap_l:
    lod.b xl1, [ix:a0]
    str.b xl1, [iy:a0]
    inc a0
    dec ex2
    jmp.nz charmap_l
    jma 0x00092800
    halt

    ; ix = string ptr
prnt_str:
    push fl
    push ex1
print_string_l:
    lod.b xl1, [ix]
    inc ix
    cmp xl1, r0
    jmp.eq print_string_end
    str.b xl1, [0x00020018]
    jmp print_string_l
print_string_end:
    pop ex1
    pop fl
    ret

    ; xl7 = char
prnt_char:
    str.b xl7, [0x00020018]
    ret

; ix = string A
; iy = string B
; FL bit0 (carry) = 1 if equal
str_cmp:
	push ix
	push iy
	push ex1
	push ex2
	push ex3
	push fl
	pop ex3
sc_l:
	lod.b xl1, [ix]
	lod.b xl2, [iy]
	cmp.b xl1, xl2
	jmp.ne sc_neq
	cmp.b xl1, 0x00
	jmp.eq sc_eq
	inc ix
	inc iy
	jmp sc_l
sc_eq:
	ldi.dw ex1, 0xFFFFFFFE
	and ex3, ex1
	ldi.dw ex1, 0x00000001
	or ex3, ex1
	jmp sc_set
sc_neq:
	ldi.dw ex1, 0xFFFFFFFE
	and ex3, ex1
sc_set:
	push ex3
	pop fl
	pop ex3
	pop ex2
	pop ex1
	pop iy
	pop ix
	ret

; ix = buffer pointer
; ex7 = error code
cur_path:
	push fl
	push ix
	push iy
	push a0
	push ex1
	lod.b xl1, [0x00082642]
	add.b xl1, 0x41
	str.b xl1, [ix]
	inc ix
	ldi.b xl1, 0x3A
	str.b xl1, [ix]
	inc ix
	ldi.b xl1, 0x5C
	str.b xl1, [ix]
	inc ix
	ldi.dw a0, 252
	ldi.dw iy, 0x00082000
cp_l:
	lod.b xl1, [iy]
	str.b xl1, [ix]
	cmp.b xl1, 0x00
	jmp.eq cp_ok
	inc iy
	inc ix
	dec a0
	jmp.eq cp_038
	jmp cp_l
cp_ok:
	xor ex7, ex7
	jmp cp_end
cp_038:
	str.b r0, [ix]
	ldi.b xl7, 0x26
cp_end:
	pop ex1
	pop a0
	pop iy
	pop ix
	pop fl
	ret

    ; xl7 = char
    ; xl6 = number of chars
prnt_chars:
    push fl
print_chars_l:
    str.b xl7, [0x00020018]
    dec xl6
    jmp.nz print_chars_l
    pop fl
    ret

get_availmem:
    push ex2
    lod.dw ex1, [0x0002000C]
    lod.dw ex2, [0x00082664]
    sub ex1, ex2
    str.dw ex1, [0x00082658]
    pop ex2
    ret

    ; ex1 = pos x
    ; ex2 = pos y
    ; ex7 = error code
st_pos:
    push ex3
    push ex4
    xor xl7, xl7
    lod.dw ex3, [0x00020060]
    lod.dw ex4, [0x00020064]
    cmp ex1, ex3
    jmp.gr set_pos_051
    cmp ex2, ex4
    jmp.gr set_pos_051
    str.dw ex1, [0x00020068]
    str.dw ex2, [0x0002006C]
set_pos_end:
    pop ex4
    pop ex3
    ret
set_pos_051:
    ldi.b xl7, 0x33
    jmp set_pos_end

    ; ex1 = res x 
    ; ex2 = res y
gt_res:
    lod.dw ex1, [0x00020060]
    lod.dw ex2, [0x00020064]
    ret

    ; ex1 = difference
check_uptime:
    push ex2
    lod.dw ex1, [0x00020028]
    lod.dw ex2, [0x00082660]
    sub ex1, ex2
    pop ex2
    ret

    ; EX1 = mem blocks
mem_free:
	push fl
	push ex1
	push ex2
	push ex3
	xor xl7, xl7
	lod.dw ex2, [0x00082664]
	lod.dw ex3, [0x00082668]
	cmp ex1, ex3
	jmp.gr mem_free_055
	lsl ex1, 12
	cmp ex1, ex2
	jmp.gr mem_free_055
	sub ex2, ex1
    add.dw ex1, 4095
	lsr ex1, 12
	sub ex3, ex1
	cmp ex3, r0
	jmp.eq mem_free_055
	lod.dw ex1, [0x0002000C]
	cmp ex2, ex1
	jmp.gr mem_free_055
	str.dw ex3, [0x00082668]
	str.dw ex2, [0x00082664]
mem_free_end:
	pop ex3
	pop ex2
	pop ex1
	pop fl
	ret
mem_free_055:
	ldi.b xl7, 55
	jmp mem_free_end

    ; EX1 = mem blocks
mem_alloc:
    push fl
    push ex1
    push ex2
    push ex3
    xor xl7, xl7
    lod.dw ex2, [0x00082664]
    lod.dw ex3, [0x0002000C]
    lsl ex1, 12
    add ex2, ex1
    cmp ex2, ex3
    jmp.gr mem_alloc_033
    lod.dw ex3, [0x00082668]
    add.dw ex1, 4095
    lsr ex1, 12
    add ex3, ex1
    str.dw ex3, [0x00082668]
    str.dw ex2, [0x00082664]
mem_alloc_end:
    pop ex3
    pop ex2
    pop ex1
    pop fl
    ret
mem_alloc_033:
    ldi.b xl7, 33
    jmp mem_alloc_end

end_app:
    lod.b xl1, [0x0008265C]
    ldi.b xl2, 0x01
    and xl1, xl2
    cmp xl1, xl2
    jmp.eq end_app_tsr

    lod.dw ex1, [0x0008266C]
    str.dw r0, [0x0008266C]
    str.dw ex1, [0x00082664]
    str.dw r0, [0x00082668]
    jma 0x00092800
end_app_tsr:
    lod.b xl1, [0x0008265C]
    not xl2
    and xl1, xl2
    str.b xl1, [0x0008265C]
    str.dw r0, [0x0008266C]
    str.dw r0, [0x00082668]
    jma 0x00092800

; ix = file path ptr
run_app:
    push fl
    push ix
    push ex1
    push ex2
    push a0
    push a1
    xor ex7, ex7
    call resolver
    cmp.b xl7, 1
    jmp.eq run_app_001
    cmp.b xl7, 14
    jmp.eq run_app_014
    cmp.b xl7, 35
    jmp.eq run_app_035
    cmp.b xl7, 36
    jmp.eq run_app_036
    cmp.b xl7, 52
    jmp.eq run_app_052
    cmp.b xl7, 53
    jmp.eq run_app_053
    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.eq run_app_001
    lod.dw ex1, [0x00082664]
    lod.dw ex2, [0x00082530]
    lsl ex2, 12
    add ex1, ex2
    lod.dw ex2, [0x0002000C]
    cmp ex1, ex2
    jmp.gr run_app_033
    copy ex2, ex1
    lod.dw ex1, [0x00082528]
    cmp.dw ex1, 0x68656620
    jmp.eq run_app_hef
    cmp.dw ex1, 0x74737220
    jmp.eq run_app_tsr
    jmp run_app_054
run_app_tsr:
    push ex2
    lod.b xl2, [0x0008265C]
    ldi.dw xl1, 0x01
    or xl2, xl1
    str.b xl2, [0x0008265C]
    pop ex2 
run_app_hef:
    lod.dw ex1, [0x00082664]
    copy iy, ex1
    copy a0, ex1
    str.dw ex1, [0x0008266C]
    str.dw ex2, [0x00082664]
    lod.dw ex2, [0x00082530]
    str.dw ex2, [0x00082668]
    xor ex1, ex1
    xor ex2, ex2
    dec ex2
    call ld_file
    ldi.b xl1, 0x0A
    str.b xl1, [0x00020018]
    jmpr a0
run_app_end:
    pop a1
    pop a0
    pop ex2
    pop ex1
    pop ix
    pop fl
    ret
run_app_001:
    ldi.b xl7, 1
    jmp run_app_end
run_app_014:
    ldi.b xl7, 14
    jmp run_app_end
run_app_033:
    ldi.b xl7, 33
    jmp run_app_end
run_app_035:
    ldi.b xl7, 35
    jmp run_app_end
run_app_036:
    ldi.b xl7, 36
    jmp run_app_end
run_app_052:
    ldi.b xl7, 52
    jmp run_app_end
run_app_053:
    ldi.b xl7, 53
    jmp run_app_end
run_app_054:
    ldi.b xl7, 54
    jmp run_app_end

; ix = file path ptr
; iy = destination (memory base)
; ex1 = file cluster offset
; ex2 = cluster count
; ex7 = error code
ld_file:
	push fl
	push ix
	push iy
	push a0
	push a1
	push ex1
	push ex2
	push ex3
	push ex4
	cmp ex2, r0
	jmp.eq lf_zero
	str.dw iy, [0x00082280]
	str.dw ex1, [0x00082284]
	str.dw ex2, [0x00082288]
	call resolver
	cmp.b xl7, 0x00
	jmp.eq lf_ok
	cmp.b xl7, 1
	jmp.eq lf_001
	cmp.b xl7, 14
	jmp.eq lf_014
	cmp.b xl7, 35
	jmp.eq lf_035
	cmp.b xl7, 36
	jmp.eq lf_036
	cmp.b xl7, 52
	jmp.eq lf_052
	cmp.b xl7, 53
	jmp.eq lf_053
	jmp lf_end
lf_zero:
	xor ex7, ex7
	jmp lf_end
lf_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.eq lf_002
	lod.dw ex3, [0x00082530]
	lod.dw ex4, [0x00082284]
	cmp ex4, ex3
	jmp.ge lf_013
	copy a0, ix
	copy a1, ix
lf_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq lf_scan_end
	cmp.b xl1, 0x5C
	jmp.eq lf_scan_sl
	inc a0
	jmp lf_scan
lf_scan_sl:
	inc a0
	copy a1, a0
	jmp lf_scan
lf_scan_end:
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082500
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
lf_cp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz lf_cp
	lod.dw ex2, [0x0008250C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.dw iy, [0x00082280]
	lod.dw ex1, [0x00082284]
	lod.dw ex2, [0x00082288]
	lod.dw a0, [0x00060034]
	callr a0
	push ex7
	lod.dw a0, [0x00060068]
	callr a0
	ldi.dw ex1, 0xFFFFFFFF
	str.dw ex1, [0x0006008C]
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
lf_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz lf_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	pop ex7
lf_end:
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
lf_001:
	ldi.b xl7, 0x01
	jmp lf_end
lf_002:
	ldi.b xl7, 0x02
	jmp lf_end
lf_013:
	ldi.b xl7, 0x0D
	jmp lf_end
lf_014:
	ldi.b xl7, 0x0E
	jmp lf_end
lf_035:
	ldi.b xl7, 0x23
	jmp lf_end
lf_036:
	ldi.b xl7, 0x24
	jmp lf_end
lf_052:
	ldi.b xl7, 0x34
	jmp lf_end
lf_053:
	ldi.b xl7, 0x35
	jmp lf_end

; ix = path ptr (file or directory)
; xl1 = attribute mask
; ex7 = error code
cl_attr:
	push fl
	push ix
	push iy
	push a0
	push a1
	push ex1
	push ex2
	push ex3
	ldi.b xl2, 0xEF
	and xl1, xl2
	str.b xl1, [0x0008228C]
	cmp.b xl1, 0x00
	jmp.eq ca_zero
	call resolver
	cmp.b xl7, 0x00
	jmp.eq ca_ok
	cmp.b xl7, 1
	jmp.eq ca_001
	cmp.b xl7, 14
	jmp.eq ca_014
	cmp.b xl7, 35
	jmp.eq ca_035
	cmp.b xl7, 36
	jmp.eq ca_036
	cmp.b xl7, 52
	jmp.eq ca_052
	cmp.b xl7, 53
	jmp.eq ca_053
	jmp ca_end
ca_zero:
	xor ex7, ex7
	jmp ca_end
ca_ok:
	copy a0, ix
	copy a1, ix
ca_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq ca_scan_end
	cmp.b xl1, 0x5C
	jmp.eq ca_scan_sl
	inc a0
	jmp ca_scan
ca_scan_sl:
	inc a0
	copy a1, a0
	jmp ca_scan
ca_scan_end:
	lod.b xl1, [a1]
	cmp.b xl1, 0x00
	jmp.eq ca_002
	cmp.b xl1, 0x5E
	jmp.ne ca_parent
	lod.b xl1, [a1+1]
	cmp.b xl1, 0x00
	jmp.eq ca_002
	cmp.b xl1, 0x04
	jmp.eq ca_002
ca_parent:
	ldi.dw iy, 0x00082200
	copy ex3, a1
	sub ex3, ix
	cmp ex3, r0
	jmp.eq ca_parent_rel
	dec ex3
	cmp ex3, r0
	jmp.eq ca_parent_root
	xor a0, a0
ca_ppath:
	cmp a0, ex3
	jmp.ge ca_ppath_end
	lod.b xl1, [ix:a0]
	str.b xl1, [iy]
	inc a0
	inc iy
	jmp ca_ppath
ca_ppath_end:
	str.b r0, [iy]
	ldi.dw ex1, 2
	cmp ex3, ex1
	jmp.ne ca_resolve
	lod.b xl1, [0x00082201]
	cmp.b xl1, 0x3A
	jmp.ne ca_resolve
	ldi.b xl1, 0x5C
	str.b xl1, [iy]
	str.b r0, [iy+1]
	jmp ca_resolve
ca_parent_rel:
	lod.b xl1, [ix]
	cmp.b xl1, 0x5C
	jmp.eq ca_parent_root
	jmp ca_parent_current
ca_parent_root:
	lod.b xl1, [0x00082642]
	add.b xl1, 0x41
	str.b xl1, [0x00082200]
	ldi.b xl1, 0x3A
	str.b xl1, [0x00082201]
	ldi.b xl1, 0x5C
	str.b xl1, [0x00082202]
	str.b r0, [0x00082203]
ca_resolve:
	ldi.dw ix, 0x00082200
	call resolver
	cmp.b xl7, 0x00
	jmp.eq ca_parent_ok
	cmp.b xl7, 1
	jmp.eq ca_014
	cmp.b xl7, 14
	jmp.eq ca_014
	cmp.b xl7, 35
	jmp.eq ca_035
	cmp.b xl7, 36
	jmp.eq ca_036
	cmp.b xl7, 52
	jmp.eq ca_052
	cmp.b xl7, 53
	jmp.eq ca_053
	jmp ca_end
ca_parent_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne ca_014
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082520
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
ca_pcp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz ca_pcp
	lod.dw ex2, [0x0008252C]
	jmp ca_load_parent
ca_parent_current:
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	lod.dw ex2, [0x0008258C]
ca_load_parent:
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.b xl1, [0x0008228C]
	lod.dw a0, [0x00060054]
	callr a0
	push ex7
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x00060098]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw a0, [0x00060068]
	callr a0
	ldi.dw ex1, 0xFFFFFFFF
	str.dw ex1, [0x0006008C]
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
ca_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz ca_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	pop ex7
ca_end:
	pop ex3
	pop ex2
	pop ex1
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
ca_001:
	ldi.b xl7, 0x01
	jmp ca_end
ca_002:
	ldi.b xl7, 0x02
	jmp ca_end
ca_014:
	ldi.b xl7, 0x0E
	jmp ca_end
ca_035:
	ldi.b xl7, 0x23
	jmp ca_end
ca_036:
	ldi.b xl7, 0x24
	jmp ca_end
ca_052:
	ldi.b xl7, 0x34
	jmp ca_end
ca_053:
	ldi.b xl7, 0x35
	jmp ca_end

; ix = path ptr (file or directory)
; xl1 = attribute mask
; ex7 = error code
st_attr:
	push fl
	push ix
	push iy
	push a0
	push a1
	push ex1
	push ex2
	push ex3
	ldi.b xl2, 0xEF
	and xl1, xl2
	str.b xl1, [0x0008228C]
	cmp.b xl1, 0x00
	jmp.eq sa_zero
	call resolver
	cmp.b xl7, 0x00
	jmp.eq sa_ok
	cmp.b xl7, 1
	jmp.eq sa_001
	cmp.b xl7, 14
	jmp.eq sa_014
	cmp.b xl7, 35
	jmp.eq sa_035
	cmp.b xl7, 36
	jmp.eq sa_036
	cmp.b xl7, 52
	jmp.eq sa_052
	cmp.b xl7, 53
	jmp.eq sa_053
	jmp sa_end
sa_zero:
	xor ex7, ex7
	jmp sa_end
sa_ok:
	copy a0, ix
	copy a1, ix
sa_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq sa_scan_end
	cmp.b xl1, 0x5C
	jmp.eq sa_scan_sl
	inc a0
	jmp sa_scan
sa_scan_sl:
	inc a0
	copy a1, a0
	jmp sa_scan
sa_scan_end:
	lod.b xl1, [a1]
	cmp.b xl1, 0x00
	jmp.eq sa_002
	cmp.b xl1, 0x5E
	jmp.ne sa_parent
	lod.b xl1, [a1+1]
	cmp.b xl1, 0x00
	jmp.eq sa_002
	cmp.b xl1, 0x04
	jmp.eq sa_002
sa_parent:
	ldi.dw iy, 0x00082200
	copy ex3, a1
	sub ex3, ix
	cmp ex3, r0
	jmp.eq sa_parent_rel
	dec ex3
	cmp ex3, r0
	jmp.eq sa_parent_root
	xor a0, a0
sa_ppath:
	cmp a0, ex3
	jmp.ge sa_ppath_end
	lod.b xl1, [ix:a0]
	str.b xl1, [iy]
	inc a0
	inc iy
	jmp sa_ppath
sa_ppath_end:
	str.b r0, [iy]
	ldi.dw ex1, 2
	cmp ex3, ex1
	jmp.ne sa_resolve
	lod.b xl1, [0x00082201]
	cmp.b xl1, 0x3A
	jmp.ne sa_resolve
	ldi.b xl1, 0x5C
	str.b xl1, [iy]
	str.b r0, [iy+1]
	jmp sa_resolve
sa_parent_rel:
	lod.b xl1, [ix]
	cmp.b xl1, 0x5C
	jmp.eq sa_parent_root
	jmp sa_parent_current
sa_parent_root:
	lod.b xl1, [0x00082642]
	add.b xl1, 0x41
	str.b xl1, [0x00082200]
	ldi.b xl1, 0x3A
	str.b xl1, [0x00082201]
	ldi.b xl1, 0x5C
	str.b xl1, [0x00082202]
	str.b r0, [0x00082203]
sa_resolve:
	ldi.dw ix, 0x00082200
	call resolver
	cmp.b xl7, 0x00
	jmp.eq sa_parent_ok
	cmp.b xl7, 1
	jmp.eq sa_014
	cmp.b xl7, 14
	jmp.eq sa_014
	cmp.b xl7, 35
	jmp.eq sa_035
	cmp.b xl7, 36
	jmp.eq sa_036
	cmp.b xl7, 52
	jmp.eq sa_052
	cmp.b xl7, 53
	jmp.eq sa_053
	jmp sa_end
sa_parent_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne sa_014
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082520
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
sa_pcp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz sa_pcp
	lod.dw ex2, [0x0008252C]
	jmp sa_load_parent
sa_parent_current:
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	lod.dw ex2, [0x0008258C]
sa_load_parent:
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.b xl1, [0x0008228C]
	lod.dw a0, [0x00060050]
	callr a0
	push ex7
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x00060098]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw a0, [0x00060068]
	callr a0
	ldi.dw ex1, 0xFFFFFFFF
	str.dw ex1, [0x0006008C]
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
sa_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz sa_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	pop ex7
sa_end:
	pop ex3
	pop ex2
	pop ex1
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
sa_001:
	ldi.b xl7, 0x01
	jmp sa_end
sa_002:
	ldi.b xl7, 0x02
	jmp sa_end
sa_014:
	ldi.b xl7, 0x0E
	jmp sa_end
sa_035:
	ldi.b xl7, 0x23
	jmp sa_end
sa_036:
	ldi.b xl7, 0x24
	jmp sa_end
sa_052:
	ldi.b xl7, 0x34
	jmp sa_end
sa_053:
	ldi.b xl7, 0x35
	jmp sa_end

; ix = file path ptr
; ex1 = clusters to remove
; ex7 = error code
shr_file:
	push fl
	push ix
	push iy
	push a0
	push a1
	push ex1
	push ex2
	push ex3
	cmp ex1, r0
	jmp.eq shr_zero
	str.dw ex1, [0x00082284]
	call resolver
	cmp.b xl7, 0x00
	jmp.eq shr_ok
	cmp.b xl7, 1
	jmp.eq shr_001
	cmp.b xl7, 14
	jmp.eq shr_014
	cmp.b xl7, 35
	jmp.eq shr_035
	cmp.b xl7, 36
	jmp.eq shr_036
	cmp.b xl7, 52
	jmp.eq shr_052
	cmp.b xl7, 53
	jmp.eq shr_053
	jmp shr_end
shr_zero:
	xor ex7, ex7
	jmp shr_end
shr_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.eq shr_002
	copy a0, ix
	copy a1, ix
shr_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq shr_scan_end
	cmp.b xl1, 0x5C
	jmp.eq shr_scan_sl
	inc a0
	jmp shr_scan
shr_scan_sl:
	inc a0
	copy a1, a0
	jmp shr_scan
shr_scan_end:
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082500
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
shr_cp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz shr_cp
	lod.dw ex2, [0x0008250C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.dw ex1, [0x00082284]
	lod.dw a0, [0x0006004C]
	callr a0
	push ex7
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x00060098]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw a0, [0x00060068]
	callr a0
	ldi.dw ex1, 0xFFFFFFFF
	str.dw ex1, [0x0006008C]
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
shr_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz shr_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	pop ex7
shr_end:
	pop ex3
	pop ex2
	pop ex1
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
shr_001:
	ldi.b xl7, 0x01
	jmp shr_end
shr_002:
	ldi.b xl7, 0x02
	jmp shr_end
shr_014:
	ldi.b xl7, 0x0E
	jmp shr_end
shr_035:
	ldi.b xl7, 0x23
	jmp shr_end
shr_036:
	ldi.b xl7, 0x24
	jmp shr_end
shr_052:
	ldi.b xl7, 0x34
	jmp shr_end
shr_053:
	ldi.b xl7, 0x35
	jmp shr_end

; ix = file path ptr
; ex1 = clusters to add
; ex7 = error code
exp_file:
	push fl
	push ix
	push iy
	push a0
	push a1
	push ex1
	push ex2
	push ex3
	cmp ex1, r0
	jmp.eq exp_zero
	str.dw ex1, [0x00082284]
	call resolver
	cmp.b xl7, 0x00
	jmp.eq exp_ok
	cmp.b xl7, 1
	jmp.eq exp_001
	cmp.b xl7, 14
	jmp.eq exp_014
	cmp.b xl7, 35
	jmp.eq exp_035
	cmp.b xl7, 36
	jmp.eq exp_036
	cmp.b xl7, 52
	jmp.eq exp_052
	cmp.b xl7, 53
	jmp.eq exp_053
	jmp exp_end
exp_zero:
	xor ex7, ex7
	jmp exp_end
exp_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.eq exp_002
	copy a0, ix
	copy a1, ix
exp_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq exp_scan_end
	cmp.b xl1, 0x5C
	jmp.eq exp_scan_sl
	inc a0
	jmp exp_scan
exp_scan_sl:
	inc a0
	copy a1, a0
	jmp exp_scan
exp_scan_end:
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082500
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
exp_cp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz exp_cp
	lod.dw ex2, [0x0008250C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.dw ex1, [0x00082284]
	lod.dw a0, [0x00060048]
	callr a0
	push ex7
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x00060098]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw a0, [0x00060068]
	callr a0
	ldi.dw ex1, 0xFFFFFFFF
	str.dw ex1, [0x0006008C]
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
exp_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz exp_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	pop ex7
	cmp.b xl7, 0x00
	jmp.eq exp_end
	cmp.b xl7, 1
	jmp.eq exp_001
	cmp.b xl7, 2
	jmp.eq exp_002
	cmp.b xl7, 3
	jmp.eq exp_003
	jmp exp_end
exp_end:
	pop ex3
	pop ex2
	pop ex1
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
exp_001:
	ldi.b xl7, 0x01
	jmp exp_end
exp_002:
	ldi.b xl7, 0x02
	jmp exp_end
exp_003:
	ldi.b xl7, 0x03
	jmp exp_end
exp_014:
	ldi.b xl7, 0x0E
	jmp exp_end
exp_035:
	ldi.b xl7, 0x23
	jmp exp_end
exp_036:
	ldi.b xl7, 0x24
	jmp exp_end
exp_052:
	ldi.b xl7, 0x34
	jmp exp_end
exp_053:
	ldi.b xl7, 0x35
	jmp exp_end

; ix = file path ptr
; iy = memory source (base)
; ex1 = cluster offset in file
; ex2 = cluster count
; ex7 = error code
upd_file:
	push fl
	push ix
	push iy
	push a0
	push a1
	push ex1
	push ex2
	push ex3
	cmp ex2, r0
	jmp.eq upd_zero
	str.dw iy, [0x00082280]
	str.dw ex1, [0x00082284]
	str.dw ex2, [0x00082288]
	call resolver
	cmp.b xl7, 0x00
	jmp.eq upd_ok
	cmp.b xl7, 1
	jmp.eq upd_001
	cmp.b xl7, 14
	jmp.eq upd_014
	cmp.b xl7, 35
	jmp.eq upd_035
	cmp.b xl7, 36
	jmp.eq upd_036
	cmp.b xl7, 52
	jmp.eq upd_052
	cmp.b xl7, 53
	jmp.eq upd_053
	jmp upd_end
upd_zero:
	xor ex7, ex7
	jmp upd_end
upd_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.eq upd_002
	copy a0, ix
	copy a1, ix
upd_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq upd_scan_end
	cmp.b xl1, 0x5C
	jmp.eq upd_scan_sl
	inc a0
	jmp upd_scan
upd_scan_sl:
	inc a0
	copy a1, a0
	jmp upd_scan
upd_scan_end:
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082500
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
upd_cp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz upd_cp
	lod.dw ex2, [0x0008250C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.dw iy, [0x00082280]
	lod.dw ex1, [0x00082284]
	lod.dw ex2, [0x00082288]
	lod.dw a0, [0x0006003C]
	callr a0
	push ex7
	lod.dw a0, [0x00060068]
	callr a0
	ldi.dw ex1, 0xFFFFFFFF
	str.dw ex1, [0x0006008C]
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
upd_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz upd_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	pop ex7
upd_end:
	pop ex3
	pop ex2
	pop ex1
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
upd_001:
	ldi.b xl7, 0x01
	jmp upd_end
upd_002:
	ldi.b xl7, 0x02
	jmp upd_end
upd_014:
	ldi.b xl7, 0x0E
	jmp upd_end
upd_035:
	ldi.b xl7, 0x23
	jmp upd_end
upd_036:
	ldi.b xl7, 0x24
	jmp upd_end
upd_052:
	ldi.b xl7, 0x34
	jmp upd_end
upd_053:
	ldi.b xl7, 0x35
	jmp upd_end

; ix = source file path
; iy = dest dir path OR dest dir + new file name
; ex7 = error code
copy_file:
	push fl
	push ix
	push iy
	push a0
	push a1
	push a2
	push ex1
	push ex2
	push ex3
	push ex4
	copy a2, ix
	str.dw iy, [0x000825E0]
	lod.b xl1, [0x00020116]
	str.b xl1, [0x000825A0]
	lod.dw ex1, [0x00060098]
	str.dw ex1, [0x0008258C]
	ldi.dw ix, 0x000600BC
	ldi.dw iy, 0x00082580
	ldi.dw a0, 32
cf_sv:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz cf_sv
	copy ix, a2
	call resolver
	cmp.b xl7, 0x00
	jmp.eq cf_src_ok
	cmp.b xl7, 1
	jmp.eq cf_001
	cmp.b xl7, 14
	jmp.eq cf_014
	cmp.b xl7, 35
	jmp.eq cf_035
	cmp.b xl7, 36
	jmp.eq cf_036
	cmp.b xl7, 52
	jmp.eq cf_052
	cmp.b xl7, 53
	jmp.eq cf_053
	jmp cf_restore
cf_src_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.eq cf_001
	lod.dw ex1, [0x0008252C]
	str.dw ex1, [0x000825C0]
	lod.dw ex1, [0x00082530]
	str.dw ex1, [0x000825C4]
	lod.b xl1, [0x0008253F]
	str.b xl1, [0x000825C8]
	lod.dw ex1, [0x00082534]
	str.dw ex1, [0x000825CC]
	lod.dw ex1, [0x00082538]
	str.dw ex1, [0x000825D0]
	lod.b xl1, [0x00082540]
	str.b xl1, [0x000825D4]
	lod.dw ex1, [0x0008250C]
	str.dw ex1, [0x000825D8]
	copy a0, a2
	copy a1, a2
cf_scan_src:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq cf_scan_src_end
	cmp.b xl1, 0x5C
	jmp.eq cf_scan_src_sl
	inc a0
	jmp cf_scan_src
cf_scan_src_sl:
	inc a0
	copy a1, a0
	jmp cf_scan_src
cf_scan_src_end:
	str.dw a1, [0x000825DC]
	call cf_fat_sync
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
cf_restore_ctx:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz cf_restore_ctx
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	lod.dw ix, [0x000825E0]
	call resolver
	cmp.b xl7, 0x00
	jmp.eq cf_dest_exists
	cmp.b xl7, 1
	jmp.eq cf_dest_new
	cmp.b xl7, 14
	jmp.eq cf_dest_new
	cmp.b xl7, 35
	jmp.eq cf_035
	cmp.b xl7, 36
	jmp.eq cf_036
	cmp.b xl7, 52
	jmp.eq cf_052
	cmp.b xl7, 53
	jmp.eq cf_053
	jmp cf_restore
cf_dest_exists:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne cf_009
	lod.b xl1, [0x00082540]
	str.b xl1, [0x000825E8]
	ldi.dw ix, 0x00082520
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
cf_dcp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz cf_dcp
	lod.dw ex2, [0x0008252C]
	str.dw ex2, [0x000825E4]
	lod.dw a1, [0x000825DC]
	jmp cf_load_parent
cf_dest_new:
	lod.dw ix, [0x000825E0]
	copy a0, ix
	copy a1, ix
cf_scan_dst:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq cf_scan_dst_end
	cmp.b xl1, 0x5C
	jmp.eq cf_scan_dst_sl
	inc a0
	jmp cf_scan_dst
cf_scan_dst_sl:
	inc a0
	copy a1, a0
	jmp cf_scan_dst
cf_scan_dst_end:
	lod.b xl1, [a1]
	cmp.b xl1, 0x00
	jmp.eq cf_037
	cmp.b xl1, 0x5E
	jmp.eq cf_037
	cmp.b xl1, 0x2E
	jmp.eq cf_037
	xor a0, a0
cf_len_name:
	lod.b xl1, [a1:a0]
	cmp.b xl1, 0x00
	jmp.eq cf_037
	cmp.b xl1, 0x20
	jmp.eq cf_037
	cmp.b xl1, 0x04
	jmp.eq cf_037
	cmp.b xl1, 0x2E
	jmp.eq cf_len_ext
	inc a0
	cmp.dw a0, 8
	jmp.gr cf_011
	jmp cf_len_name
cf_len_ext:
	inc a0
	xor ex2, ex2
cf_len_ext_l:
	lod.b xl1, [a1:a0]
	cmp.b xl1, 0x00
	jmp.eq cf_len_ok
	cmp.b xl1, 0x20
	jmp.eq cf_len_ok
	cmp.b xl1, 0x04
	jmp.eq cf_len_ok
	inc a0
	inc ex2
	cmp.b xl2, 4
	jmp.gr cf_012
	jmp cf_len_ext_l
cf_len_ok:
	lod.dw ix, [0x000825E0]
	ldi.dw iy, 0x00082200
	copy ex3, a1
	sub ex3, ix
	cmp ex3, r0
	jmp.eq cf_parent_current
	dec ex3
	xor a0, a0
cf_ppath:
	cmp a0, ex3
	jmp.ge cf_ppath_end
	lod.b xl1, [ix:a0]
	str.b xl1, [iy]
	inc a0
	inc iy
	jmp cf_ppath
cf_ppath_end:
	str.b r0, [iy]
	lod.b xl1, [0x00082200]
	cmp.b xl1, 0x00
	jmp.eq cf_parent_root
	lod.b xl1, [0x00082201]
	cmp.b xl1, 0x3A
	jmp.ne cf_parent_resolve
	lod.b xl1, [0x00082202]
	cmp.b xl1, 0x00
	jmp.ne cf_parent_resolve
	ldi.b xl1, 0x5C
	str.b xl1, [0x00082202]
	str.b r0, [0x00082203]
	jmp cf_parent_resolve
cf_parent_root:
	ldi.b xl1, 0x5C
	str.b xl1, [0x00082200]
	str.b r0, [0x00082201]
cf_parent_resolve:
	ldi.dw ix, 0x00082200
	call resolver
	cmp.b xl7, 0x00
	jmp.eq cf_parent_ok
	cmp.b xl7, 1
	jmp.eq cf_014
	cmp.b xl7, 14
	jmp.eq cf_014
	cmp.b xl7, 35
	jmp.eq cf_035
	cmp.b xl7, 36
	jmp.eq cf_036
	cmp.b xl7, 52
	jmp.eq cf_052
	cmp.b xl7, 53
	jmp.eq cf_053
	jmp cf_restore
cf_parent_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne cf_014
	lod.b xl1, [0x00082540]
	str.b xl1, [0x000825E8]
	ldi.dw ix, 0x00082520
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
cf_pcp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz cf_pcp
	lod.dw ex2, [0x0008252C]
	str.dw ex2, [0x000825E4]
	jmp cf_load_parent
cf_parent_current:
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x000825E8]
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x000825E4]
cf_load_parent:
	call cf_fat_sync
	lod.b xl1, [0x000825E8]
	str.b xl1, [0x00020116]
	lod.dw ex2, [0x000825E4]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.dw a0, [0x00060030]
	callr a0
	cmp.b xl7, 0x00
	jmp.eq cf_009
	copy ix, a1
	lod.b xl6, [0x000825C8]
	lod.dw a0, [0x00060038]
	callr a0
	cmp.b xl7, 0x00
	jmp.ne cf_restore
	lod.dw ex1, [0x000825C4]
	cmp ex1, r0
	jmp.eq cf_pre_flush
	dec ex1
	jmp.eq cf_pre_flush
	copy ix, a1
	lod.dw a0, [0x00060048]
	callr a0
	cmp.b xl7, 0x00
	jmp.ne cf_restore
cf_pre_flush:
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x000825E4]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw a0, [0x00060068]
	callr a0
	copy ix, a1
	lod.dw a0, [0x00060030]
	callr a0
	cmp.b xl7, 0x00
	jmp.ne cf_restore
	ldi.dw iy, 0x00080000
	add iy, a7
	lod.dw ex1, [iy+12]
	str.dw ex1, [0x000825EC]
cf_loop_init:
	xor a2, a2
cf_loop:
	lod.dw ex1, [0x000825C4]
	cmp a2, ex1
	jmp.ge cf_data_done
	xor ex1, ex1
	xor ex2, ex2
	lod.b xl1, [0x000825D4]
	lod.b xl2, [0x00020116]
	cmp ex1, ex2
	jmp.eq cf_src_drv_ok
	call cf_fat_sync
	lod.b xl1, [0x000825D4]
	str.b xl1, [0x00020116]
cf_src_drv_ok:
	lod.dw ex2, [0x000825D8]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	lod.dw ix, [0x000825DC]
	ldi.dw iy, 0x0004F000
	copy ex1, a2
	xor ex2, ex2
	inc ex2
	lod.dw a0, [0x00060034]
	callr a0
	cmp.b xl7, 0x00
	jmp.ne cf_restore
	xor ex1, ex1
	xor ex2, ex2
	lod.b xl1, [0x000825E8]
	lod.b xl2, [0x00020116]
	cmp ex1, ex2
	jmp.eq cf_dst_drv_ok
	call cf_fat_sync
	lod.b xl1, [0x000825E8]
	str.b xl1, [0x00020116]
cf_dst_drv_ok:
	lod.dw ex2, [0x000825EC]
	cmp ex2, r0
	jmp.eq cf_016
	ldi.dw ex3, 0x00003FFF
	cmp ex2, ex3
	jmp.gr cf_016
	xor ex3, ex3
	inc ex3
	ldi.dw ix, 0x0004F000
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw ex2, [0x000825EC]
	lod.dw a0, [0x00060060]
	callr a0
	ldi.dw iy, 0x00070000
	copy ix, ex2
	ldi.dw ex3, 0x00003FFF
	and ix, ex3
	lsl ix, 2
	lod.dw ex1, [iy:ix]
	str.dw ex1, [0x000825EC]
	inc a2
	jmp cf_loop
cf_data_done:
	xor ex1, ex1
	xor ex2, ex2
	lod.b xl1, [0x000825E8]
	lod.b xl2, [0x00020116]
	cmp ex1, ex2
	jmp.eq cf_dst_drv_ok2
	call cf_fat_sync
	lod.b xl1, [0x000825E8]
	str.b xl1, [0x00020116]
cf_dst_drv_ok2:
	lod.dw ex2, [0x000825E4]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
cf_record:
	copy ix, a1
	lod.dw a0, [0x00060030]
	callr a0
	cmp.b xl7, 0x00
	jmp.ne cf_flush
	ldi.dw iy, 0x00080000
	add iy, a7
	lod.dw ex1, [0x000825C4]
	str.dw ex1, [iy+16]
	lod.b xl1, [0x000825C8]
	str.b xl1, [iy+31]
	lod.dw ex1, [0x000825CC]
	str.dw ex1, [iy+20]
	lod.dw ex1, [0x000825D0]
	str.dw ex1, [iy+24]
	ldi.dw ix, 0x00060090
	lod.dw ex1, [ix]
	ldi.dw ex3, 0x00000002
	or ex1, ex3
	str.dw ex1, [ix]
cf_flush:
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x000825E4]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	ldi.dw ix, 0x00060090
	lod.dw ex1, [ix]
	ldi.dw ex3, 0xFFFFFFFD
	and ex1, ex3
	str.dw ex1, [ix]
	xor ex7, ex7
cf_restore:
	call cf_fat_sync
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
cf_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz cf_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
cf_end:
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	pop a2
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
cf_001:
	ldi.b xl7, 0x01
	jmp cf_restore
cf_003:
	ldi.b xl7, 0x03
	jmp cf_restore
cf_009:
	ldi.b xl7, 0x09
	jmp cf_restore
cf_010:
	ldi.b xl7, 0x0A
	jmp cf_restore
cf_011:
	ldi.b xl7, 0x0B
	jmp cf_restore
cf_012:
	ldi.b xl7, 0x0C
	jmp cf_restore
cf_014:
	ldi.b xl7, 0x0E
	jmp cf_restore
cf_016:
	ldi.b xl7, 0x10
	jmp cf_restore
cf_035:
	ldi.b xl7, 0x23
	jmp cf_restore
cf_036:
	ldi.b xl7, 0x24
	jmp cf_restore
cf_037:
	ldi.b xl7, 0x25
	jmp cf_restore
cf_052:
	ldi.b xl7, 0x34
	jmp cf_restore
cf_053:
	ldi.b xl7, 0x35
	jmp cf_restore
cf_fat_sync:
	push a0
	push ex1
	lod.dw a0, [0x00060068]
	callr a0
	ldi.dw ex1, 0xFFFFFFFF
	str.dw ex1, [0x0006008C]
	pop ex1
	pop a0
	ret

; ix = path ptr (last element = new dir name)
; ex7 = error code
make_dir:
	push fl
	push ix
	push iy
	push a0
	push a1
	push a2
	push ex1
	push ex2
	push ex3
	copy a2, ix
	lod.b xl1, [0x00020116]
	str.b xl1, [0x000825A0]
	lod.dw ex1, [0x00060098]
	str.dw ex1, [0x0008258C]
	ldi.dw ix, 0x000600BC
	ldi.dw iy, 0x00082580
	ldi.dw a0, 32
make_dir_sv:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz make_dir_sv
	copy a0, a2
	copy a1, a2
make_dir_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq make_dir_scan_end
	cmp.b xl1, 0x5C
	jmp.eq make_dir_scan_sl
	inc a0
	jmp make_dir_scan
make_dir_scan_sl:
	inc a0
	copy a1, a0
	jmp make_dir_scan
make_dir_scan_end:
	lod.b xl1, [a1]
	cmp.b xl1, 0x00
	jmp.eq make_dir_037
	cmp.b xl1, 0x5E
	jmp.eq make_dir_037
	xor a0, a0
make_dir_len:
	lod.b xl1, [a1:a0]
	cmp.b xl1, 0x00
	jmp.eq make_dir_len_ok
	cmp.b xl1, 0x20
	jmp.eq make_dir_len_ok
	cmp.b xl1, 0x04
	jmp.eq make_dir_len_ok
	cmp.b xl1, 0x2E
	jmp.eq make_dir_len_ext
	inc a0
	cmp.dw a0, 8
	jmp.gr make_dir_011
	jmp make_dir_len
make_dir_len_ext:
	inc a0
	xor ex2, ex2
make_dir_len_ext_l:
	lod.b xl1, [a1:a0]
	cmp.b xl1, 0x00
	jmp.eq make_dir_len_ok
	cmp.b xl1, 0x20
	jmp.eq make_dir_len_ok
	cmp.b xl1, 0x04
	jmp.eq make_dir_len_ok
	inc a0
	inc ex2
	cmp.b xl2, 4
	jmp.gr make_dir_012
	jmp make_dir_len_ext_l
make_dir_len_ok:
	ldi.dw iy, 0x00082200
	copy ex3, a1
	sub ex3, a2
	cmp ex3, r0
	jmp.eq make_dir_parent_current
	dec ex3
	xor a0, a0
make_dir_ppath:
	cmp a0, ex3
	jmp.ge make_dir_ppath_end
	lod.b xl1, [a2:a0]
	str.b xl1, [iy]
	inc a0
	inc iy
	jmp make_dir_ppath
make_dir_ppath_end:
	str.b r0, [iy]
	lod.b xl1, [0x00082200]
	cmp.b xl1, 0x00
	jmp.eq make_dir_parent_current
	ldi.dw ix, 0x00082200
	call resolver
	cmp.b xl7, 0x00
	jmp.eq make_dir_parent_ok
	cmp.b xl7, 1
	jmp.eq make_dir_014
	cmp.b xl7, 14
	jmp.eq make_dir_014
	cmp.b xl7, 35
	jmp.eq make_dir_035
	cmp.b xl7, 36
	jmp.eq make_dir_036
	cmp.b xl7, 52
	jmp.eq make_dir_052
	cmp.b xl7, 53
	jmp.eq make_dir_053
	jmp make_dir_restore
make_dir_parent_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne make_dir_014
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082500
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
make_dir_pcp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz make_dir_pcp
	lod.dw ex2, [0x0008252C]
	jmp make_dir_load_parent
make_dir_parent_current:
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	lod.dw ex2, [0x0008258C]
make_dir_load_parent:
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.dw a0, [0x00060030]
	callr a0
	cmp.b xl7, 0x00
	jmp.eq make_dir_009
	copy ix, a1
	lod.dw a0, [0x0006001C]
	callr a0
	cmp.b xl7, 0x00
	jmp.eq make_dir_flush
	cmp.b xl7, 3
	jmp.eq make_dir_003
	cmp.b xl7, 9
	jmp.eq make_dir_009
	cmp.b xl7, 10
	jmp.eq make_dir_010
	jmp make_dir_restore
make_dir_flush:
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x00060098]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw a0, [0x00060068]
	callr a0
	xor ex7, ex7
make_dir_restore:
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
make_dir_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz make_dir_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
make_dir_end:
	pop ex3
	pop ex2
	pop ex1
	pop a2
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
make_dir_003:
	ldi.b xl7, 0x03
	jmp make_dir_restore
make_dir_009:
	ldi.b xl7, 0x09
	jmp make_dir_restore
make_dir_010:
	ldi.b xl7, 0x0A
	jmp make_dir_restore
make_dir_011:
	ldi.b xl7, 0x0B
	jmp make_dir_restore
make_dir_012:
	ldi.b xl7, 0x0C
	jmp make_dir_restore
make_dir_014:
	ldi.b xl7, 0x0E
	jmp make_dir_restore
make_dir_035:
	ldi.b xl7, 0x23
	jmp make_dir_restore
make_dir_036:
	ldi.b xl7, 0x24
	jmp make_dir_restore
make_dir_037:
	ldi.b xl7, 0x25
	jmp make_dir_restore
make_dir_052:
	ldi.b xl7, 0x34
	jmp make_dir_restore
make_dir_053:
	ldi.b xl7, 0x35
	jmp make_dir_restore

    ; ix = dir path ptr
    ; ex7 = error code
del_dir:
    push fl
    push ix
    push iy
    push a0
    push a1
    push a2
    push ex1
    push ex2
    push ex3
    call resolver
    cmp.b xl7, 1
    jmp.eq del_dir_014
    cmp.b xl7, 14
    jmp.eq del_dir_014
    cmp.b xl7, 35
    jmp.eq del_dir_035
    cmp.b xl7, 36
    jmp.eq del_dir_036
    cmp.b xl7, 52
    jmp.eq del_dir_052
    cmp.b xl7, 53
    jmp.eq del_dir_053

    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.ne del_dir_014

    lod.dw ex2, [0x00020118]
    add.dw ex2, 4095
    lsr ex2, 12
    inc ex2
    inc ex2
    lod.dw ex1, [0x0008252C]
    cmp ex1, ex2
    jmp.eq del_dir_002
    lod.dw a2, [0x0008252C]

    copy a0, ix
    copy a1, ix
del_dir_scan:
    lod.b xl1, [a0]
    cmp.b xl1, 0x00
    jmp.eq del_dir_scan_end
    cmp.b xl1, 0x5C
    jmp.eq del_dir_scan_sl
    inc a0
    jmp del_dir_scan
del_dir_scan_sl:
    inc a0
    copy a1, a0
    jmp del_dir_scan
del_dir_scan_end:

    ldi.dw iy, 0x00082200
    copy ex3, a1
    sub ex3, ix
    cmp ex3, r0
    jmp.eq del_dir_parent_current
    dec ex3
    xor a0, a0
del_dir_ppath:
    cmp a0, ex3
    jmp.ge del_dir_ppath_end
    lod.b xl1, [ix:a0]
    str.b xl1, [iy]
    inc a0
    inc iy
    jmp del_dir_ppath
del_dir_ppath_end:
    str.b r0, [iy]
    lod.b xl1, [0x00082200]
    cmp.b xl1, 0x00
    jmp.eq del_dir_parent_current
    ldi.dw ix, 0x00082200
    call resolver
    cmp.b xl7, 0x00
    jmp.ne del_dir_014
    lod.b xl1, [0x00082540]
    str.b xl1, [0x00020116]
    lod.dw ex2, [0x0008252C]
    jmp del_dir_load_parent

del_dir_parent_current:
    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    lod.dw ex2, [0x0008258C]

del_dir_load_parent:
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0

    copy ix, a1
    lod.dw a0, [0x00060020]
    callr a0
    cmp.b xl7, 0x00
    jmp.eq del_dir_ok
    cmp.b xl7, 0x01
    jmp.eq del_dir_014
    cmp.b xl7, 0x02
    jmp.eq del_dir_002
    cmp.b xl7, 0x0F
    jmp.eq del_dir_015
    jmp del_dir_restore

del_dir_ok:
    lod.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
    copy ix, a1
    lod.dw a0, [0x00060030]
    callr a0
    cmp.b xl7, 0x00
    jmp.ne del_dir_flush
    ldi.dw iy, 0x00080000
    add iy, a7
    ldi.dw ex1, 32
del_dir_clr:
    str.b r0, [iy]
    inc iy
    dec ex1
    jmp.nz del_dir_clr
    ldi.dw ix, 0x00060090
    lod.dw ex1, [ix]
    ldi.dw ex3, 0x00000002
    or ex1, ex3
    str.dw ex1, [ix]
del_dir_flush:
    ldi.dw ix, 0x00080000
    lod.dw ex2, [0x00060098]
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.dw a0, [0x00060068]
    callr a0

    xor ex7, ex7
    lod.dw ex1, [0x0008258C]
    cmp ex1, a2
    jmp.eq del_dir_root
    jmp del_dir_restore

del_dir_root:
    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    str.b xl1, [0x00082642]
    lod.dw ex2, [0x00020118]
    add.dw ex2, 4095
    lsr ex2, 12
    inc ex2
    inc ex2
    str.dw ex2, [0x00060098]
    push ex2
    ldi.dw ix, 0x000600DC
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
del_dir_root_cp:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz del_dir_root_cp
    pop ex2
    str.dw ex2, [0x000600C8]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
    str.b r0, [0x00082000]
    str.b r0, [0x0008265E]
    jmp del_dir_end

del_dir_restore:
    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    ldi.dw ix, 0x00082580
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
del_dir_cp2:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz del_dir_cp2
    lod.dw ex2, [0x0008258C]
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
del_dir_end:
    pop ex3
    pop ex2
    pop ex1
    pop a2
    pop a1
    pop a0
    pop iy
    pop ix
    pop fl
    ret

del_dir_002:
    ldi.b xl7, 0x02
    jmp del_dir_restore
del_dir_014:
    ldi.b xl7, 0x0E
    jmp del_dir_restore
del_dir_015:
    ldi.b xl7, 0x0F
    jmp del_dir_restore
del_dir_035:
    ldi.b xl7, 0x23
    jmp del_dir_restore
del_dir_036:
    ldi.b xl7, 0x24
    jmp del_dir_restore
del_dir_052:
    ldi.b xl7, 0x34
    jmp del_dir_restore
del_dir_053:
    ldi.b xl7, 0x35
    jmp del_dir_restore

    ; ix = path ptr (old name)
    ; iy = new name ptr
    ; ex7 = error code
ren_dir:
    push fl
    push ix
    push iy
    push a0
    push a1
    push a2
    push ex1
    push ex2
    push ex3
    copy a2, iy
    call resolver
    cmp.b xl7, 1
    jmp.eq rd_014
    cmp.b xl7, 14
    jmp.eq rd_014
    cmp.b xl7, 35
    jmp.eq rd_035
    cmp.b xl7, 36
    jmp.eq rd_036
    cmp.b xl7, 52
    jmp.eq rd_052
    cmp.b xl7, 53
    jmp.eq rd_053

    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.ne rd_014

    lod.dw ex2, [0x00020118]
    add.dw ex2, 4095
    lsr ex2, 12
    inc ex2
    inc ex2
    lod.dw ex1, [0x0008252C]
    cmp ex1, ex2
    jmp.eq rd_002

    copy a0, ix
    copy a1, ix
rd_scan:
    lod.b xl1, [a0]
    cmp.b xl1, 0x00
    jmp.eq rd_scan_end
    cmp.b xl1, 0x5C
    jmp.eq rd_scan_sl
    inc a0
    jmp rd_scan
rd_scan_sl:
    inc a0
    copy a1, a0
    jmp rd_scan
rd_scan_end:
    lod.b xl1, [a2]
    cmp.b xl1, 0x00
    jmp.eq rd_037
    xor a0, a0
rd_len_name:
    lod.b xl1, [a2:a0]
    cmp.b xl1, 0x00
    jmp.eq rd_len_ok
    cmp.b xl1, 0x20
    jmp.eq rd_len_ok
    cmp.b xl1, 0x04
    jmp.eq rd_len_ok
    cmp.b xl1, 0x2E
    jmp.eq rd_len_ext
    inc a0
    cmp.dw a0, 8
    jmp.gr rd_011
    jmp rd_len_name
rd_len_ext:
    inc a0
    xor ex1, ex1
    xor ex2, ex2
rd_len_ext_l:
    lod.b xl1, [a2:a0]
    cmp.b xl1, 0x00
    jmp.eq rd_len_ok
    cmp.b xl1, 0x20
    jmp.eq rd_len_ok
    cmp.b xl1, 0x04
    jmp.eq rd_len_ok
    inc a0
    inc ex2
    cmp.b xl2, 4
    jmp.gr rd_012
    jmp rd_len_ext_l
rd_len_ok:
    xor a0, a0
rd_eq:
    lod.b xl1, [a1:a0]
    lod.b xl2, [a2:a0]
    cmp xl1, xl2
    jmp.ne rd_neq
    inc a0
    cmp.b xl1, 0x00
    jmp.ne rd_eq
    jmp rd_restore

rd_neq:
    ldi.dw iy, 0x00082200
    copy ex3, a1
    sub ex3, ix
    cmp ex3, r0
    jmp.eq rd_parent_current
    dec ex3
    xor a0, a0
rd_ppath:
    cmp a0, ex3
    jmp.ge rd_ppath_end
    lod.b xl1, [ix:a0]
    str.b xl1, [iy]
    inc a0
    inc iy
    jmp rd_ppath
rd_ppath_end:
    str.b r0, [iy]
    lod.b xl1, [0x00082200]
    cmp.b xl1, 0x00
    jmp.eq rd_parent_current
    ldi.dw ix, 0x00082200
    call resolver
    cmp.b xl7, 0x00
    jmp.ne rd_014
    lod.b xl1, [0x00082540]
    str.b xl1, [0x00020116]
    lod.dw ex2, [0x0008252C]
    jmp rd_load_parent

rd_parent_current:
    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    lod.dw ex2, [0x0008258C]

rd_load_parent:
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
    jmp rd_rename
rd_rename:
    copy ix, a2
    lod.dw a0, [0x00060030]
    callr a0
    cmp.b xl7, 0x00
    jmp.eq rd_009

    copy ix, a1
    copy iy, a2
    lod.dw a0, [0x00060044]
    callr a0
    cmp.b xl7, 1
    jmp.eq rd_014

    ldi.dw ix, 0x00080000
    lod.dw ex2, [0x00060098]
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.dw a0, [0x00060068]
    callr a0
    xor ex7, ex7

rd_restore:
    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    ldi.dw ix, 0x00082580
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
rd_cp2:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz rd_cp2
    lod.dw ex2, [0x0008258C]
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
rd_end:
    pop ex3
    pop ex2
    pop ex1
    pop a2
    pop a1
    pop a0
    pop iy
    pop ix
    pop fl
    ret

rd_002:
    ldi.b xl7, 0x02
    jmp rd_end
rd_009:
    ldi.b xl7, 0x09
    jmp rd_end
rd_011:
    ldi.b xl7, 0x0B
    jmp rd_end
rd_012:
    ldi.b xl7, 0x0C
    jmp rd_end
rd_014:
    ldi.b xl7, 0x0E
    jmp rd_end
rd_035:
    ldi.b xl7, 0x23
    jmp rd_end
rd_036:
    ldi.b xl7, 0x24
    jmp rd_end
rd_037:
    ldi.b xl7, 0x25
    jmp rd_end
rd_052:
    ldi.b xl7, 0x34
    jmp rd_end
rd_053:
    ldi.b xl7, 0x35
    jmp rd_end

    ; ix = path ptr (old name)
    ; iy = new name ptr
    ; ex7 = error code
ren_file:
    push fl
    push ix
    push iy
    push a0
    push a1
    push a2
    push ex1
    push ex2
    push ex3
    copy a2, iy
    call resolver
    cmp.b xl7, 1
    jmp.eq ren_001
    cmp.b xl7, 14
    jmp.eq ren_014
    cmp.b xl7, 35
    jmp.eq ren_035
    cmp.b xl7, 36
    jmp.eq ren_036
    cmp.b xl7, 52
    jmp.eq ren_052
    cmp.b xl7, 53
    jmp.eq ren_053

    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.eq ren_001

    copy a0, ix
    copy a1, ix
ren_scan:
    lod.b xl1, [a0]
    cmp.b xl1, 0x00
    jmp.eq ren_scan_end
    cmp.b xl1, 0x5C
    jmp.eq ren_scan_sl
    inc a0
    jmp ren_scan
ren_scan_sl:
    inc a0
    copy a1, a0
    jmp ren_scan
ren_scan_end:
    lod.b xl1, [a2]
    cmp.b xl1, 0x00
    jmp.eq ren_037
    xor a0, a0
ren_len_name:
    lod.b xl1, [a2:a0]
    cmp.b xl1, 0x00
    jmp.eq ren_len_ok
    cmp.b xl1, 0x20
    jmp.eq ren_len_ok
    cmp.b xl1, 0x04
    jmp.eq ren_len_ok
    cmp.b xl1, 0x2E
    jmp.eq ren_len_ext
    inc a0
    cmp.dw a0, 8
    jmp.gr ren_011
    jmp ren_len_name
ren_len_ext:
    inc a0
    xor ex1, ex1
    xor ex2, ex2
ren_len_ext_l:
    lod.b xl1, [a2:a0]
    cmp.b xl1, 0x00
    jmp.eq ren_len_ok
    cmp.b xl1, 0x20
    jmp.eq ren_len_ok
    cmp.b xl1, 0x04
    jmp.eq ren_len_ok
    inc a0
    inc ex2
    cmp.b xl2, 4
    jmp.gr ren_012
    jmp ren_len_ext_l
ren_len_ok:
    xor a0, a0
ren_eq:
    lod.b xl1, [a1:a0]
    lod.b xl2, [a2:a0]
    cmp xl1, xl2
    jmp.ne ren_neq
    inc a0
    cmp.b xl1, 0x00
    jmp.ne ren_eq
    jmp ren_restore

ren_neq:
    lod.b xl1, [0x00082540]
    str.b xl1, [0x00020116]
    lod.dw ex2, [0x0008250C]

ren_parent:
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0

    copy ix, a2
    lod.dw a0, [0x00060030]
    callr a0
    cmp.b xl7, 0x00
    jmp.eq ren_009

    copy ix, a1
    copy iy, a2
    lod.dw a0, [0x00060044]
    callr a0
    cmp.b xl7, 1
    jmp.eq ren_001

    ldi.dw ix, 0x00080000
    lod.dw ex2, [0x00060098]
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.dw a0, [0x00060068]
    callr a0
    xor ex7, ex7

ren_restore:
    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    ldi.dw ix, 0x00082580
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
ren_cp2:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz ren_cp2
    lod.dw ex2, [0x0008258C]
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
ren_end:
    pop ex3
    pop ex2
    pop ex1
    pop a2
    pop a1
    pop a0
    pop iy
    pop ix
    pop fl
    ret

ren_001:
    ldi.b xl7, 0x01
    jmp ren_end
ren_009:
    ldi.b xl7, 0x09
    jmp ren_end
ren_011:
    ldi.b xl7, 0x0B
    jmp ren_end
ren_012:
    ldi.b xl7, 0x0C
    jmp ren_end
ren_014:
    ldi.b xl7, 0x0E
    jmp ren_end
ren_035:
    ldi.b xl7, 0x23
    jmp ren_end
ren_036:
    ldi.b xl7, 0x24
    jmp ren_end
ren_037:
    ldi.b xl7, 0x25
    jmp ren_end
ren_052:
    ldi.b xl7, 0x34
    jmp ren_end
ren_053:
    ldi.b xl7, 0x35
    jmp ren_end

    ; ix = path ptr
cmd_cd:
    push fl
    push ex1
    push ex2
    push ex3
    push ix
    push iy
    push a0

    xor ex1, ex1
    xor ex7, ex7

    call resolver
    cmp.b xl7, 1
    jmp.eq cmd_cd_001
    cmp.b xl7, 14
    jmp.eq cmd_cd_014
    cmp.b xl7, 35
    jmp.eq cmd_cd_035
    cmp.b xl7, 36
    jmp.eq cmd_cd_036
    cmp.b xl7, 52
    jmp.eq cmd_cd_052
    cmp.b xl7, 53
    jmp.eq cmd_cd_053

    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.ne cmd_cd_014

    ldi.dw ix, 0x00080000
    lod.dw ex2, [0x00060098]
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.b xl1, [0x00082540]
    lod.b xl2, [0x00020116]
    cmp xl1, xl2
    jmp.eq cmd_cd_skip
    str.b xl1, [0x00020116]
    str.b xl1, [0x00082642]
cmd_cd_skip:
    ldi.dw ix, 0x00082500
    ldi.dw iy, 0x000600BC
    ldi.dw ex2, 32
    xor a0, a0
cmd_cd_l:
    lod.b xl1, [ix:a0]
    str.b xl1, [iy:a0]
    inc a0
    dec ex2
    jmp.nz cmd_cd_l
    lod.dw ex2, [ix+12]
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
    ldi.dw ix, 0x00082100
    ldi.dw iy, 0x00082000
    xor a0, a0
cmd_cd_l1:
    lod.b xl1, [ix:a0]
    str.b xl1, [iy:a0]
    cmp.b xl1, 0x00
    jmp.eq cmd_cd_end
    inc a0
    cmp.dw a0, 0x00000100
    jmp.ls cmd_cd_l1
    ldi.dw a0, 0x000000FF
    str.b r0, [iy:a0]
cmd_cd_end:
    pop a0
    pop iy
    pop ix
    pop ex3
    pop ex2
    pop ex1
    pop fl
    ret
cmd_cd_001:
    ldi.b xl7, 0x01
    jmp cmd_cd_end
cmd_cd_014:
    ldi.b xl7, 0x0E
    jmp cmd_cd_end
cmd_cd_035:
    ldi.b xl7, 35
    jmp cmd_cd_end
cmd_cd_036:
    ldi.b xl7, 36
    jmp cmd_cd_end
cmd_cd_052:
    ldi.b xl7, 52
    jmp cmd_cd_end
cmd_cd_053:
    ldi.b xl7, 53
    jmp cmd_cd_end

    ; ix = path ptr (last element = file name to remove)
    ; ex7 = error code
rm_file:
    push fl
    push ix
    push iy
    push a0
    push a1
    push ex1
    push ex2
    push ex3

    call resolver
    cmp.b xl7, 1
    jmp.eq rm_001
    cmp.b xl7, 0
    jmp.eq rm_delete
    cmp.b xl7, 14
    jmp.eq rm_014
    cmp.b xl7, 35
    jmp.eq rm_035
    cmp.b xl7, 36
    jmp.eq rm_036
    cmp.b xl7, 52
    jmp.eq rm_052
    cmp.b xl7, 53
    jmp.eq rm_053
    jmp rm_end

rm_delete:
    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.eq rm_002

    copy a0, ix
    copy a1, ix
rm_scan:
    lod.b xl1, [a0]
    cmp.b xl1, 0x00
    jmp.eq rm_scan_end
    cmp.b xl1, 0x5C
    jmp.eq rm_scan_slash
    inc a0
    jmp rm_scan
rm_scan_slash:
    inc a0
    copy a1, a0
    jmp rm_scan
rm_scan_end:
    lod.b xl1, [0x00082540]
    str.b xl1, [0x00020116]
    ldi.dw ix, 0x00082500
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
rm_cp:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz rm_cp
    lod.dw ex2, [0x0008250C]
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0

    copy ix, a1
    lod.dw a0, [0x00060040]
    callr a0
    push ex7

    ldi.dw ix, 0x00080000
    lod.dw ex2, [0x00060098]
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.dw a0, [0x00060068]
    callr a0

    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    ldi.dw ix, 0x00082580
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
rm_cp2:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz rm_cp2
    lod.dw ex2, [0x0008258C]
    str.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060160]
    callr a0
    pop ex7
    jmp rm_end

rm_001:
    ldi.b xl7, 0x01
    jmp rm_end
rm_002:
    ldi.b xl7, 0x02
    jmp rm_end
rm_014:
    ldi.b xl7, 0x0E
    jmp rm_end
rm_035:
    ldi.b xl7, 0x23
    jmp rm_end
rm_036:
    ldi.b xl7, 0x24
    jmp rm_end
rm_052:
    ldi.b xl7, 0x34
    jmp rm_end
rm_053:
    ldi.b xl7, 0x35
    jmp rm_end
rm_end:
    pop ex3
    pop ex2
    pop ex1
    pop a1
    pop a0
    pop iy
    pop ix
    pop fl
    ret

; ix = path ptr (last element = new file name)
; ex7 = error code
crt_file:
	push fl
	push ix
	push iy
	push a0
	push a1
	push a2
	push ex1
	push ex2
	push ex3
	copy a2, ix
	lod.b xl1, [0x00020116]
	str.b xl1, [0x000825A0]
	lod.dw ex1, [0x00060098]
	str.dw ex1, [0x0008258C]
	ldi.dw ix, 0x000600BC
	ldi.dw iy, 0x00082580
	ldi.dw a0, 32
crt_sv:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz crt_sv
	copy a0, a2
	copy a1, a2
crt_scan:
	lod.b xl1, [a0]
	cmp.b xl1, 0x00
	jmp.eq crt_scan_end
	cmp.b xl1, 0x5C
	jmp.eq crt_scan_sl
	inc a0
	jmp crt_scan
crt_scan_sl:
	inc a0
	copy a1, a0
	jmp crt_scan
crt_scan_end:
	lod.b xl1, [a1]
	cmp.b xl1, 0x00
	jmp.eq crt_037
	cmp.b xl1, 0x5E
	jmp.eq crt_037
	xor a0, a0
crt_len:
	lod.b xl1, [a1:a0]
	cmp.b xl1, 0x00
	jmp.eq crt_len_ok
	cmp.b xl1, 0x20
	jmp.eq crt_len_ok
	cmp.b xl1, 0x04
	jmp.eq crt_len_ok
	cmp.b xl1, 0x2E
	jmp.eq crt_len_ext
	inc a0
	cmp.dw a0, 8
	jmp.gr crt_011
	jmp crt_len
crt_len_ext:
	inc a0
	xor ex2, ex2
crt_len_ext_l:
	lod.b xl1, [a1:a0]
	cmp.b xl1, 0x00
	jmp.eq crt_len_ok
	cmp.b xl1, 0x20
	jmp.eq crt_len_ok
	cmp.b xl1, 0x04
	jmp.eq crt_len_ok
	inc a0
	inc ex2
	cmp.b xl2, 4
	jmp.gr crt_012
	jmp crt_len_ext_l
crt_len_ok:
	ldi.dw iy, 0x00082200
	copy ex3, a1
	sub ex3, a2
	cmp ex3, r0
	jmp.eq crt_parent_current
	lod.b xl1, [a2+1]
	cmp.b xl1, 0x3A
	jmp.ne crt_prefix_rootchk
	cmp.dw ex3, 2
	jmp.ne crt_prefix_copy
	lod.b xl1, [a2]
	str.b xl1, [0x00082200]
	ldi.b xl1, 0x3A
	str.b xl1, [0x00082201]
	ldi.b xl1, 0x5C
	str.b xl1, [0x00082202]
	str.b r0, [0x00082203]
	jmp crt_resolve
crt_prefix_rootchk:
	cmp.dw ex3, 1
	jmp.ne crt_prefix_copy
	lod.b xl1, [a2]
	cmp.b xl1, 0x5C
	jmp.ne crt_prefix_copy
	lod.b xl1, [0x00082642]
	add.b xl1, 0x41
	str.b xl1, [0x00082200]
	ldi.b xl1, 0x3A
	str.b xl1, [0x00082201]
	ldi.b xl1, 0x5C
	str.b xl1, [0x00082202]
	str.b r0, [0x00082203]
	jmp crt_resolve
crt_prefix_copy:
	dec ex3
	xor a0, a0
crt_ppath:
	cmp a0, ex3
	jmp.ge crt_ppath_end
	lod.b xl1, [a2:a0]
	str.b xl1, [iy]
	inc a0
	inc iy
	jmp crt_ppath
crt_ppath_end:
	str.b r0, [iy]
crt_resolve:
	ldi.dw ix, 0x00082200
	call resolver
	cmp.b xl7, 0x00
	jmp.eq crt_parent_ok
	cmp.b xl7, 1
	jmp.eq crt_014
	cmp.b xl7, 14
	jmp.eq crt_014
	cmp.b xl7, 35
	jmp.eq crt_035
	cmp.b xl7, 36
	jmp.eq crt_036
	cmp.b xl7, 52
	jmp.eq crt_052
	cmp.b xl7, 53
	jmp.eq crt_053
	jmp crt_restore
crt_parent_ok:
	lod.b xl1, [0x0008253F]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne crt_014
	lod.b xl1, [0x00082540]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082500
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
crt_pcp:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz crt_pcp
	lod.dw ex2, [0x0008252C]
	jmp crt_load_parent
crt_parent_current:
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	lod.dw ex2, [0x0008258C]
crt_load_parent:
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
	copy ix, a1
	lod.dw a0, [0x00060030]
	callr a0
	cmp.b xl7, 0x00
	jmp.eq crt_009
	copy ix, a1
	ldi.b xl6, 0
	lod.dw a0, [0x00060038]
	callr a0
	cmp.b xl7, 0x00
	jmp.eq crt_flush
	cmp.b xl7, 3
	jmp.eq crt_003
	cmp.b xl7, 9
	jmp.eq crt_009
	cmp.b xl7, 10
	jmp.eq crt_010
	jmp crt_restore
crt_flush:
	ldi.dw ix, 0x00080000
	lod.dw ex2, [0x00060098]
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060164]
	callr a0
	lod.dw a0, [0x00060068]
	callr a0
	xor ex7, ex7
crt_restore:
	lod.b xl1, [0x000825A0]
	str.b xl1, [0x00020116]
	ldi.dw ix, 0x00082580
	ldi.dw iy, 0x000600BC
	ldi.dw a0, 32
crt_cp2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec a0
	jmp.nz crt_cp2
	lod.dw ex2, [0x0008258C]
	str.dw ex2, [0x00060098]
	ldi.dw ix, 0x00080000
	xor ex3, ex3
	inc ex3
	lod.dw a0, [0x00060160]
	callr a0
crt_end:
	pop ex3
	pop ex2
	pop ex1
	pop a2
	pop a1
	pop a0
	pop iy
	pop ix
	pop fl
	ret
crt_003:
	ldi.b xl7, 0x03
	jmp crt_restore
crt_009:
	ldi.b xl7, 0x09
	jmp crt_restore
crt_010:
	ldi.b xl7, 0x0A
	jmp crt_restore
crt_011:
	ldi.b xl7, 0x0B
	jmp crt_restore
crt_012:
	ldi.b xl7, 0x0C
	jmp crt_restore
crt_014:
	ldi.b xl7, 0x0E
	jmp crt_restore
crt_035:
	ldi.b xl7, 0x23
	jmp crt_restore
crt_036:
	ldi.b xl7, 0x24
	jmp crt_restore
crt_037:
	ldi.b xl7, 0x25
	jmp crt_restore
crt_052:
	ldi.b xl7, 0x34
	jmp crt_restore
crt_053:
	ldi.b xl7, 0x35
	jmp crt_restore

    ; ix = path ptr
    ; iy = destination (4096 bytes)
    ; ex7 = error code
dirls:
    push fl
    push ix
    push iy
    push a0
    push ex1
    push ex2
    push ex3
    lod.b xl1, [0x00020116]
    push ex1

    call resolver
    cmp.b xl7, 1
    jmp.eq dirls_001
    cmp.b xl7, 14
    jmp.eq dirls_014
    cmp.b xl7, 35
    jmp.eq dirls_035
    cmp.b xl7, 36
    jmp.eq dirls_036
    cmp.b xl7, 52
    jmp.eq dirls_052
    cmp.b xl7, 53
    jmp.eq dirls_053

    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.ne dirls_014

    lod.dw ex2, [0x0008252C]
    lod.b xl1, [0x00082540]
    str.b xl1, [0x00020116]
    xor ex3, ex3
    inc ex3
    copy ix, iy
    lod.dw a0, [0x00060160]
    callr a0

    pop ex1
    str.b xl1, [0x00020116]
    xor ex7, ex7
    jmp dirls_end

dirls_001:
    pop ex1
    ldi.b xl7, 0x01
    jmp dirls_end
dirls_014:
    pop ex1
    ldi.b xl7, 0x0E
    jmp dirls_end
dirls_035:
    pop ex1
    ldi.b xl7, 0x23
    jmp dirls_end
dirls_036:
    pop ex1
    ldi.b xl7, 0x24
    jmp dirls_end
dirls_052:
    pop ex1
    ldi.b xl7, 0x34
    jmp dirls_end
dirls_053:
    pop ex1
    ldi.b xl7, 0x35
    jmp dirls_end
dirls_end:
    pop ex3
    pop ex2
    pop ex1
    pop a0
    pop iy
    pop ix
    pop fl
    ret

    ; ix = path ptr
resolver:
    push fl
    push ix
    push iy
    push a0
    push a1
    push ex1
    push ex2
    push ex3
    push a2

    xor ex7, ex7
    xor a0, a0
    ldi.dw iy, 0x00082400
    lod.b xl1, [0x00020116]
    str.b xl1, [0x000825A0]
    ldi.b xl1, 1
    str.b xl1, [0x000825A1]

resolver_copy_path:
    lod.b xl1, [ix:a0]
    cmp.b xl1, 0x00
    jmp.eq resolver_copy_path_end
    str.b xl1, [iy:a0]
    inc a0
    jmp resolver_copy_path

resolver_copy_path_end:
    add ix, a0
    str.b r0, [iy:a0]
    ldi.dw iy, 0x00082580
    lod.dw a0, [0x00060028]
    callr a0
    ldi.dw iy, 0x00082400
    lod.b xl1, [iy+1]
    cmp.b xl1, 0x3A
    jmp.ne resolver_skip_chkdisk
    str.b r0, [0x000825A1]
    call resolver_chkdisk
    cmp.b xl7, 0x24
    jmp.eq resolver_036
    cmp.b xl7, 0x34
    jmp.eq resolver_052
    lod.dw ex1, [0x00020118]
    add.dw ex1, 4095
    lsr ex1, 12
    inc ex1
    inc ex1
    str.dw ex1, [0x00060098]
    push ex1
    ldi.dw ix, 0x000600DC
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
resolver_sync_root:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz resolver_sync_root
    pop ex1
    str.dw ex1, [0x000600C8]
resolver_skip_chkdisk:
    xor a0, a0
    ldi.dw iy, 0x00082400
    ldi.dw a1, 3
    lod.b xl1, [iy]
    cmp.b xl1, 0x3A
    jmp.eq resolver_035
    cmp.b xl1, 0x5C
    jmp.eq resolver_remletter_0x5C
    cmp.b xl1, 0x2E
    jmp.eq resolver_remletter_0x2E
    lod.b xl1, [iy+1]
    cmp.b xl1, 0x3A
    jmp.eq resolver_remletter
    jmp resolver_remove_0x5C

resolver_remletter_0x5C:
    str.b r0, [0x000825A1]
    dec a1
resolver_remletter_0x2E:
    dec a1
resolver_remletter:
    lod.b xl1, [iy:a1]
    str.b xl1, [iy:a0]
    inc a0
    inc a1
    cmp.b xl1, 0x00
    jmp.ne resolver_remletter
    str.b r0, [iy:a0]
    xor a0, a0
    lod.b xl1, [iy]
    cmp.b xl1, 0x00
    jmp.eq resolver_root

resolver_remove_0x5C:
    ldi.b xl2, 0x04
    lod.b xl1, [iy:a0]
    inc a0
    cmp.b xl1, 0x00
    jmp.eq resolver_remove_0x5C_end
    cmp.b xl1, 0x5C
    jmp.ne resolver_remove_0x5C
    str.b xl2, [iy:a0-1]
    jmp resolver_remove_0x5C
resolver_remove_0x5C_end:
    str.b xl2, [iy:a0-1]
    str.b r0, [iy:a0]
    lod.b xl1, [ix-1]
    cmp.b xl1, 0x5C
    jmp.ne resolver_remove_end
    str.b r0, [iy:a0-1]

resolver_remove_end:
    ldi.dw ix, 0x00082400
    lod.b xl1, [ix]
    cmp.b xl1, 0x00
    jmp.eq resolver_root
resolver_remove_l:
    copy a1, ix
    lod.b xl1, [ix]
    cmp.b xl1, 0x5E
    jmp.eq resolver_comp_parent
    cmp.b xl1, 0x2E
    jmp.eq resolver_comp_dot
resolver_do_load:
    xor ex7, ex7
    lod.dw a0, [0x00060018]
    callr a0
    cmp.b xl7, 14
    jmp.eq resolver_014
    cmp.b xl7, 1
    jmp.eq resolver_nodir
    jmp resolver_offset
resolver_comp_parent:
    lod.dw ex1, [0x00020118]
    add.dw ex1, 4095
    lsr ex1, 12
    inc ex1
    inc ex1
    lod.dw ex2, [0x00060098]
    cmp ex2, ex1
    jmp.eq resolver_offset
    jmp resolver_do_load
resolver_comp_dot:
    lod.b xl1, [ix+1]
    cmp.b xl1, 0x04
    jmp.eq resolver_offset
    cmp.b xl1, 0x00
    jmp.eq resolver_offset
    jmp resolver_do_load
resolver_offset:
    lod.b xl1, [ix]
    inc ix
    cmp.b xl1, 0x04
    jmp.ne resolver_offset
    lod.b xl1, [ix]
    cmp.b xl1, 0x00
    jmp.eq resolver_getentry
    jmp resolver_remove_l

resolver_root:
    str.b r0, [0x000825A1]
    lod.dw ex2, [0x00020118]
    add.dw ex2, 4095
    lsr ex2, 12
    inc ex2
    inc ex2
    ldi.dw ix, 0x000600DC
    ldi.dw iy, 0x00082500
    ldi.dw a0, 32
resolver_root_l1:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz resolver_root_l1
    str.dw ex2, [0x0008250C]
    ldi.dw ix, 0x000600DC
    ldi.dw iy, 0x00082520
    ldi.dw a0, 32
resolver_root_l2:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz resolver_root_l2
    str.dw ex2, [0x0008252C]
    lod.b xl1, [0x00020116]
    str.b xl1, [0x00082540]
    ldi.dw a2, 0x000823FF
    xor ex7, ex7
    jmp resolver_return

resolver_getentry:
    ldi.dw iy, 0x00082500
    lod.dw a0, [0x00060028]
    callr a0
    ldi.dw iy, 0x00082520
    lod.dw a0, [0x00060028]
    callr a0
    lod.b xl1, [0x00020116]
    str.b xl1, [0x00082540]
    xor ex7, ex7
    jmp resolver_success

resolver_014:
    lod.dw a0, [0x00060030]
    callr a0
    cmp.b xl7, 0x01
    jmp.eq resolver_001
    ldi.dw iy, 0x00082500
    lod.dw a0, [0x00060028]
    callr a0
    ldi.dw ix, 0x00080000
    ldi.dw iy, 0x00082520
    ldi.dw a0, 32
resolver_014_l:
    lod.b xl1, [ix:a7]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz resolver_014_l
    lod.b xl1, [0x00020116]
    str.b xl1, [iy]
    xor ex7, ex7
    jmp resolver_success

resolver_success:
    lod.b xl1, [0x0008253F]
    ldi.b xl2, 0x10
    and xl1, xl2
    cmp xl1, xl2
    jmp.eq resolver_success_dir
    copy a2, a1
    dec a2
    jmp resolver_return
resolver_success_dir:
    lod.dw ex1, [0x00020118]
    add.dw ex1, 4095
    lsr ex1, 12
    inc ex1
    inc ex1
    lod.dw ex2, [0x00060098]
    cmp ex2, ex1
    jmp.eq resolver_success_root
    copy a2, ix
    dec a2
    jmp resolver_return
resolver_success_root:
    str.b r0, [0x000825A1]
    ldi.dw a2, 0x000823FF
    jmp resolver_return

resolver_return:
    lod.b xl1, [0x000825A1]
    cmp.b xl1, 0x00
    jmp.eq resolver_build_start
    ldi.dw ix, 0x00082000
    xor ex1, ex1
resolver_len_cur:
    lod.b xl2, [ix]
    cmp.b xl2, 0x00
    jmp.eq resolver_len_cur_end
    inc ix
    inc ex1
    jmp resolver_len_cur
resolver_len_cur_end:
    copy ex2, a2
    ldi.dw ex3, 0x00082400
    cmp a2, ex3
    jmp.ge resolver_reslen_sub
    xor ex2, ex2
    jmp resolver_reslen_done
resolver_reslen_sub:
    sub ex2, ex3
resolver_reslen_done:
    copy ex3, ex1
    add ex3, ex2
    cmp ex1, r0
    jmp.eq resolver_nosep
    cmp ex2, r0
    jmp.eq resolver_nosep
    inc ex3
resolver_nosep:
    cmp.dw ex3, 0x00000100
    jmp.ge resolver_053
resolver_build_start:
    ldi.dw iy, 0x00082100
    ldi.dw a0, 0x00082100
    lod.b xl1, [0x000825A1]
    cmp.b xl1, 0x00
    jmp.eq resolver_build_res
    ldi.dw ix, 0x00082000
resolver_build_cur:
    lod.b xl1, [ix]
    cmp.b xl1, 0x00
    jmp.eq resolver_build_res
    str.b xl1, [iy]
    inc ix
    inc iy
    jmp resolver_build_cur
resolver_build_res:
    ldi.dw ix, 0x00082400
resolver_build_comp:
    cmp ix, a2
    jmp.ge resolver_build_end
    lod.b xl1, [ix]
    cmp.b xl1, 0x5E
    jmp.eq resolver_build_pop
    cmp iy, a0
    jmp.eq resolver_build_nosep
    ldi.b xl1, 0x5C
    str.b xl1, [iy]
    inc iy
resolver_build_nosep:
    lod.b xl1, [ix]
    cmp.b xl1, 0x04
    jmp.eq resolver_build_next
    cmp.b xl1, 0x00
    jmp.eq resolver_build_end
    str.b xl1, [iy]
    inc ix
    inc iy
    jmp resolver_build_nosep
resolver_build_next:
    inc ix
    jmp resolver_build_comp
resolver_build_pop:
    cmp ix, a2
    jmp.ge resolver_build_pop_do
    lod.b xl1, [ix]
    inc ix
    cmp.b xl1, 0x04
    jmp.eq resolver_build_pop_do
    cmp.b xl1, 0x00
    jmp.eq resolver_build_end
    jmp resolver_build_pop
resolver_build_pop_do:
    cmp iy, a0
    jmp.ls resolver_build_comp
resolver_build_pop_l:
    cmp iy, a0
    jmp.ls resolver_build_pop_sep
    lod.b xl1, [iy-1]
    cmp.b xl1, 0x5C
    jmp.eq resolver_build_pop_sep
    dec iy
    jmp resolver_build_pop_l
resolver_build_pop_sep:
    cmp iy, a0
    jmp.ls resolver_build_comp
    dec iy
    jmp resolver_build_comp
resolver_build_end:
    str.b r0, [iy]
    push ex7
    lod.dw a0, [0x00060068]
    callr a0
    pop ex7
    ldi.dw ex1, 0xFFFFFFFF
    str.dw ex1, [0x0006008C]
    lod.b xl1, [0x000825A0]
    str.b xl1, [0x00020116]
    str.b xl1, [0x00082642]
    ldi.dw ix, 0x00082580
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
resolver_return_l:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz resolver_return_l
    ldi.dw ix, 0x00080000
    lod.dw ex2, [0x0008258C]
    str.dw ex2, [0x00060098]
    xor ex3, ex3
    inc ex3
    push ex7
    lod.dw a0, [0x00060160]
    callr a0
    pop ex7

resolver_end:
    pop a2
    pop ex3
    pop ex2
    pop ex1
    pop a1
    pop a0
    pop iy
    pop ix
    pop fl
    ret

resolver_035:
    xor a2, a2
    ldi.b xl7, 0x23
    jmp resolver_errfill
resolver_036:
    xor a2, a2
    ldi.b xl7, 0x24
    jmp resolver_errfill
resolver_052:
    xor a2, a2
    ldi.b xl7, 0x34
    jmp resolver_errfill
resolver_053:
    xor a2, a2
    str.b r0, [0x000825A1]
    ldi.b xl7, 0x35
    jmp resolver_errfill

resolver_nodir:
    push ix
    xor a0, a0
nodir_scan:
    lod.b xl1, [ix]
    cmp.b xl1, 0x2E
    jmp.eq nodir_dot
    cmp.b xl1, 0x04
    jmp.eq nodir_term
    cmp.b xl1, 0x00
    jmp.eq nodir_check
    inc ix
    jmp nodir_scan
nodir_dot:
    ldi.b a0, 1
    inc ix
    jmp nodir_scan
nodir_term:
    inc ix
    lod.b xl1, [ix]
    cmp.b xl1, 0x00
    jmp.ne nodir_isdir
nodir_check:
    cmp a0, r0
    jmp.ne nodir_isfile
nodir_isdir:
    pop ix
    copy a2, ix
    dec a2
    ldi.b xl7, 0x0E
    jmp resolver_errfill
nodir_isfile:
    pop ix
    copy a2, ix
    dec a2
    jmp resolver_001

resolver_001:
    ldi.b xl7, 0x01
resolver_errfill:
    push ex7
    ldi.dw iy, 0x00082500
    lod.dw a0, [0x00060028]
    callr a0
    pop ex7
    ldi.dw iy, 0x00082520
    ldi.dw a0, 32
errfill_clr:
    str.b r0, [iy]
    inc iy
    dec a0
    jmp.nz errfill_clr
    lod.b xl1, [0x00020116]
    str.b xl1, [iy]
    jmp resolver_return

    ; iy = string ptr
resolver_chkdisk:
    push fl
    push ex1
    push a7
    push ex2
    push ex3
    push a0

    xor ex7, ex7
    lod.b xl1, [iy+1]
    cmp.b xl1, 0x3A
    jmp.ne resolver_chkdisk_end

    lod.b xl1, [iy]
    lod.dw a7, [0x00020116]
    sub.b xl1, 0x41
    cmp xl1, a7
    jmp.eq resolver_ldroot

    str.b xl1, [0x00020116]
    push ex1
    lod.dw ex1, [0x00020118]
    cmp ex1, r0
    pop ex1
    str.dw a7, [0x00020116]
    jmp.eq resolver_chkdisk_036
    str.b xl1, [0x00020116]

    push ix
    xor ex2, ex2
    copy ex3, ex2
    inc ex3
    ldi.dw ix, 0x0004FC00
    lod.dw a0, [0x00030104]
    callr a0

    pop ix
    lod.dw ex2, [0x0004FC04]
    cmp.dw ex2, 0x9B010000
    jmp.ne resolver_chkdisk_052

resolver_ldroot:
    str.b a7, [0x00020116]
    lod.dw ex2, [0x00060098]
    push ix
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.dw a0, [0x00060068]
    callr a0
    lod.dw a7, [0x00020116]
    pop ix
    str.b xl1, [0x00020116]
    str.b xl1, [0x00082642]
    lod.dw ex2, [0x00020118]
    cmp ex2, r0
    jmp.eq resolver_chkdisk_036
    add.dw ex2, 4095
    lsr ex2, 12
    inc ex2
    inc ex2
    xor ex3, ex3
    inc ex3
    push ix
    ldi.dw ix, 0x00080000
    lod.dw a0, [0x00060160]
    callr a0
    pop ix
    push ix
    push iy
    lod.dw ex2, [0x00020118]
    add.dw ex2, 4095
    lsr ex2, 12
    inc ex2
    inc ex2
    str.dw ex2, [0x00060098]
    push ex2
    ldi.dw ix, 0x000600DC
    ldi.dw iy, 0x000600BC
    ldi.dw a0, 32
ldroot_sync:
    lod.b xl1, [ix]
    str.b xl1, [iy]
    inc ix
    inc iy
    dec a0
    jmp.nz ldroot_sync
    pop ex2
    str.dw ex2, [0x000600C8]
    pop iy
    pop ix
resolver_chkdisk_end:
    pop a0
    pop ex3
    pop ex2
    pop a7
    pop ex1
    pop fl
    ret
resolver_chkdisk_052:
    str.dw a7, [0x00020116]
    ldi.b xl7, 52
    jmp resolver_chkdisk_end
resolver_chkdisk_036:
    ldi.b xl7, 36
    jmp resolver_chkdisk_end
    
c816_00: .dd 0x00000000, 0x00000000, 0x00000000, 0x00000000
c816_01: .dd 0x0000007E, 0x81A58181, 0xBD998181, 0x7E000000
c816_02: .dd 0x0000007E, 0xFFDBFFFF, 0xC3E7FFFF, 0x7E000000
c816_03: .dd 0x00000000, 0x006CFEFE, 0xFEFE7C38, 0x10000000
c816_04: .dd 0x00000000, 0x0010387C, 0xFE7C3810, 0x00000000
c816_05: .dd 0x00000000, 0x183C3CE7, 0xE7E71818, 0x3C000000
c816_06: .dd 0x00000000, 0x183C7EFF, 0xFF7E1818, 0x3C000000
c816_07: .dd 0x00000000, 0x0000183C, 0x3C180000, 0x00000000
c816_08: .dd 0x00000000, 0x00000000, 0x00000000, 0x00000000
c816_09: .dd 0x00000000, 0x003C6642, 0x42663C00, 0x00000000
c816_0A: .dd 0x00000000, 0x00000000, 0x00000000, 0x00000000
c816_0B: .dd 0x00001E0E, 0x1A3278CC, 0xCCCCCC78, 0x00000000
c816_0C: .dd 0x00003C66, 0x6666663C, 0x187E1818, 0x00000000
c816_0D: .dd 0x003F333F, 0x30303030, 0x70F0E000, 0x00000000
c816_0E: .dd 0x007F637F, 0x63636363, 0x67E7E6C0, 0x00000000
c816_0F: .dd 0x00001818, 0xDB3CE73C, 0xDB181800, 0x00000000
c816_10: .dd 0x000080C0, 0xE0F0F8FC, 0xF8F0E0C0, 0x80000000
c816_11: .dd 0x00000206, 0x0E1E3E7E, 0x3E1E0E06, 0x02000000
c816_12: .dd 0x00000018, 0x3C7E1818, 0x187E3C18, 0x00000000
c816_13: .dd 0x00000066, 0x66666666, 0x66660066, 0x66000000
c816_14: .dd 0x0000007E, 0xDADADA7A, 0x1A1A1A1A, 0x1A000000
c816_15: .dd 0x00007CC6, 0x60386CC6, 0xC66C380C, 0xC67C0000
c816_16: .dd 0x00000000, 0x00000000, 0x00FEFEFE, 0xFE000000
c816_17: .dd 0x00000018, 0x3C7E1818, 0x187E3C18, 0x7E000000
c816_18: .dd 0x00000018, 0x3C7E1818, 0x18181818, 0x18000000
c816_19: .dd 0x00000018, 0x18181818, 0x18187E3C, 0x18000000
c816_1A: .dd 0x00000000, 0x0000180C, 0xFE0C1800, 0x00000000
c816_1B: .dd 0x00000000, 0x00003060, 0xFE603000, 0x00000000
c816_1C: .dd 0x00000000, 0x000000C0, 0xC0C0FE00, 0x00000000
c816_1D: .dd 0x00000000, 0x00002466, 0xFF662400, 0x00000000
c816_1E: .dd 0x00000000, 0x00103838, 0x7C7CFEFE, 0x00000000
c816_1F: .dd 0x00000000, 0x00FEFE7C, 0x7C383810, 0x00000000