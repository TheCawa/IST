.org 0x00092800

.TEXT
init:
    ldi.dw sp, 0x000A2800
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]

    ldi.b xl1, 0x02
    str.b xl1, [0x00020019]
    ldi.b xl1, 0x04
    str.b xl1, [0x00020019]
    xor ex1, ex1

    ldi.b ix, 0x0A
    str.b ix, [0x00020018]
    lod.b ix, [0x00082642]
    add.b ix, 0x41
    str.b ix, [0x00020018]
    ldi.dw ix, cmd
    call print
    ldi.dw ix, 0x00082000
    call print
    ldi.dw ix, cmd1
    call print
    xor a7, a7
    ldi.dw ix, 0x00082300
main:
    call wait_key
    cmp.b xl7, 0x08
    jmp.eq backspace_handler
    cmp.b xl7, 0x7F
    jmp.eq backspace_handler
    cmp.b xl7, 0x0D
    jmp.eq enter_handler
    cmp.dw a7, 0x000000FF
    jmp.ge main
    str.b xl7, [0x00020018]
    str.b xl7, [ix:a7]
    inc a7
    jmp main
    halt

backspace_handler:
    cmp a7, r0
    jmp.eq main
    dec a7
    str.b r0, [ix:a7]

    ldi.b xl7, 0x08
    str.b xl7, [0x00020018]
    ldi.b xl7, 0x20
    str.b xl7, [0x00020018]
    ldi.b xl7, 0x08
    str.b xl7, [0x00020018]
    jmp main

enter_handler:
    str.b r0, [ix:a7]
    copy a6, a7
    str.b a6, [0x00082641]
    cmp.b a7, 0x00
    jmp.eq enter_handler_end
    xor a7, a7
    call parse_command
    ldi.dw ix, 0x00082300
eh_uppercase:
    lod.b xl7, [ix:a7]
    cmp.b xl7, 0x00
    jmp.eq eh_skip1
    cmp.b xl7, 0x61
    jmp.ls eh_skip0
    cmp.b xl7, 0x7A
    jmp.gr eh_skip0
    sub.b xl7, 0x20
    str.b xl7, [ix:a7]
eh_skip0:
    inc a7  
    jmp eh_uppercase
eh_skip1:
    xor a7, a7
    ldi.dw iy, cmdt_cls
    ldi.dw ex3, 57 ; Amount of commands
check_cmd:
    xor a7, a7
    lod.dw a0, [iy]
check_cmd_l:
    lod.b xl1, [a0:a7]
    lod.b xl2, [ix:a7]
    cmp xl1, xl2
    jmp.ne check_cmd_next
    cmp.b xl2, 0x00
    jmp.eq check_cmd_lda
    inc a7
    jmp check_cmd_l
check_cmd_next:
    add.dw iy, 8
    dec ex3
    jmp.nz check_cmd
    jmp cmd_unknown
check_cmd_lda:
    lod.dw a1, [iy+4]
    xor a7, a7
    callr a1
enter_handler_end:
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    push ix
    lod.b ix, [0x00082642]
    add.b ix, 0x41
    str.b ix, [0x00020018]
    ldi.dw ix, cmd
    call print
    ldi.dw ix, 0x00082000
    call print
    ldi.dw ix, cmd1
    call print
    pop ix

    ldi.dw ix, 0x00082300
    xor a4, a4
    ldi.dw a5, 64
enter_handler_clrbuf:
    str.dw r0, [ix:a4]
    add.dw a4, 4
    dec a5
    jmp.nz enter_handler_clrbuf
    xor a7, a7
    jmp main

cmd_unknown:
    push ix
    xor a7, a7
    ldi.dw ix, unknown_cmd
    call print
    ldi.b ix, 0x0A
    str.b ix, [0x00020018]
    lod.b ix, [0x00082642]
    add.b ix, 0x41
    str.b ix, [0x00020018]

    ldi.dw ix, cmd
    call print
    ldi.dw ix, 0x00082000
    call print
    ldi.dw ix, cmd1
    call print
    pop ix
    jmp main

    ; xl1 = target drive
    ; flush FAT, switch drive byte, probe sector0 -> 0xA3C00,
    ; recompute fat_size (ceil), invalidate FAT page cache
sh_select_drive:
    push fl
    push ix
    push a0
    push ex1
    push ex2
    push ex3
    lod.dw a0, [0x00060068]
    callr a0
    str.b xl1, [0x00020116]
    xor ex2, ex2
    xor ex3, ex3
    inc ex3
    ldi.dw ix, 0x000A3C00
    lod.dw a0, [0x00030104]
    callr a0
    lod.dw ex2, [0x00020118]
    add.dw ex2, 4095
    lsr ex2, 12
    str.dw ex2, [0x00060088]
    ldi.dw ex1, 0xFFFFFFFF
    str.dw ex1, [0x0006008C]
    pop ex3
    pop ex2
    pop ex1
    pop a0
    pop ix
    pop fl
    ret

cmd_fsinfo:
    push fl
    push ix
    push a0
    push a1
    push ex1
    push ex2
    push ex3
    push ex6
    push ex7
    ldi.dw ix, fsinfo_listing
    call print
    ldi.b xl6, 40
    ldi.b xl7, 0x3D
    call print_unary
    ldi.dw ix, fsinfo_header
    call print
    lod.b xl6, [0x00020116]
    ldi.dw ex3, 16
    xor ex2, ex2
cmd_fsinfo_l:
    copy xl1, xl2
    call sh_select_drive
    lod.dw ex1, [0x00020118]
    cmp ex1, r0
    jmp.eq cmd_fsinfo_skip
    ldi.dw ix, 0x000A3C00
    lod.dw ex1, [ix+4]
    ldi.dw ex7, 0xFF000000
    and ex1, ex7
    cmp.dw ex1, 0x9B000000
    jmp.ne cmd_fsinfo_skip
    copy ex1, ex2
    add.b xl1, 0x41
    str.b xl1, [0x00020018]
    ldi.b xl1, 0x3A
    str.b xl1, [0x00020018]
    ldi.dw a1, 7
    str.dw a1, [0x00020068]
    lod.dw ex1, [0x00020118]
    call dw2d
    add.dw a1, 12
    str.dw a1, [0x00020068]
    lod.dw a0, [0x00060010]
    callr a0
    lsl ex1, 2
    call dw2d
    add.dw a1, 12
    str.dw a1, [0x00020068]
    lod.dw a0, [0x0006016C]
    callr a0
    call dw2d
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
cmd_fsinfo_skip:
    inc ex2
    dec ex3
    jmp.nz cmd_fsinfo_l
    copy xl1, xl6
    call sh_select_drive
    pop ex7
    pop ex6
    pop ex3
    pop ex2
    pop ex1
    pop a1
    pop a0
    pop ix
    pop fl
    ret

cmd_cls:
    sub.dw sp, 4
    jmp init

cmd_help:
    push ix
    push ex6
    push ex7

    ldi.dw ix, help_msg
    call print

    ldi.b xl7, 0x3D
    ldi.b xl6, 15
    call print_unary

    ldi.dw ix, help_hdb
    call print

    ldi.b xl7, 0x2D
    ldi.b xl6, 43
    call print_unary

    ldi.dw ix, help_cls
    call print

    lod.b xl7, [0x0002001A]
    cmp.b xl7, 0x11
    jmp.eq cmd_help_skipkey
    cmp.b xl7, 0x13
    jmp.eq cmd_help_skipkey
    cmp.b xl7, 0x14
    jmp.eq cmd_help_skipkey
    cmp.b xl7, 0x15
    jmp.eq cmd_help_skipkey
    cmp.b xl7, 0x16
    jmp.eq cmd_help_skipkey
    
    ldi.dw ix, help_press
    call print
    call wait_key
cmd_help_skipkey:
    ldi.dw ix, help_rmdir
    call print
    lod.b xl7, [0x0002001A]
    cmp.b xl7, 0x11
    jmp.eq cmd_help_skipkey0
    cmp.b xl7, 0x13
    jmp.eq cmd_help_skipkey0
    cmp.b xl7, 0x14
    jmp.eq cmd_help_skipkey0
    cmp.b xl7, 0x15
    jmp.eq cmd_help_skipkey0
    cmp.b xl7, 0x16
    jmp.eq cmd_help_skipkey0
    ldi.dw ix, help_press1
    call print
    call wait_key
cmd_help_skipkey0:
    ldi.dw ix, help_shutdown
    call print
    pop ex7
    pop ex6
    pop ix
    ret

cmd_uptime:
    push ex1
    push ex2
    push ex7
    push a0
    lod.dw a0, [0x0008285C]
    callr a0
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    ldi.b xl7, 0x3A
    copy ex2, ex1
    div.dw ex1, 3600
    rem.dw ex2, 3600
    call dw2d
    str.b xl7, [0x00020018]
    copy ex1, ex2
    div.dw ex1, 60
    rem.dw ex2, 60
    call dw2d
    str.b xl7, [0x00020018]
    copy ex1, ex2
    call dw2d
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    pop a0
    pop ex1
    pop ex2
    pop ex7
    ret

cmd_type:
    ret

cmd_echo:
    push xl7
    push ix
    lod.b xl7, [0x00082640]
    cmp.b xl7, 0x00
    jmp.eq cmd_echo_034
    lod.dw ix, [0x00082604]
    lod.b xl7, [ix]
    cmp.b xl7, 0x22
    jmp.ne cmd_echo_034
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    inc ix
cmd_echo_l:
    lod.b xl7, [ix]
    cmp.b xl7, 0x0A
    jmp.eq cmd_echo_end
    cmp.b xl7, 0x22
    jmp.eq cmd_echo_end
    cmp.b xl7, 0x5C
    jmp.ne cmd_echo_put
    inc ix
    lod.b xl7, [ix]
    cmp.b xl7, 0x6E
    jmp.eq cmd_echo_nl
    ldi.b xl7, 0x5C
    str.b xl7, [0x00020018]
    jmp cmd_echo_l
cmd_echo_nl:
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    inc ix
    jmp cmd_echo_l
cmd_echo_put:
    str.b xl7, [0x00020018]
    inc ix
    jmp cmd_echo_l
cmd_echo_end:
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    pop ix
    pop xl7
    ret
cmd_echo_034:
    ldi.dw ix, invalid_parameter
    call print
    pop ix
    pop xl7
    ret

cmd_ver:
    push ix
    ldi.dw ix, ver_msg
    call print
    pop ix
    ret

cmd_mem:
    push ex1
    push ex2
    push ex3
    push ex7
    push ix
    push iy
    ldi.b xl7, 0x4B
    ldi.dw iy, sep
    ldi.dw ix, mem_all
    call print
    lod.dw ex1, [0x0002000C]
    copy ex3, ex1
    call dw2d
    ldi.dw ix, mem_sys
    call print
    ldi.dw ex1, 0x00060000
    call dw2d
    ldi.dw ix, mem_dos
    call print
    ldi.dw ex1, 0x00060000
    push ex3
    lod.dw ex3, [0x00082664]
    sub ex3, ex1
    copy ex1, ex3
    pop ex3
    call dw2d
    ldi.dw ix, mem_free
    call print
    copy ex1, ex3
    lod.dw ex3, [0x00082664]
    sub ex1, ex3
    call dw2d
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    pop iy
    pop ix
    pop ex7
    pop ex3
    pop ex2
    pop ex1
    ret

cmd_date:
    push ex1
    push ex2
    push ex3
    push ex4
    lod.dw ex1, [0x00020023]
    copy ex2, ex1
    copy ex3, ex1
    ldi.dw ex4, 0xFF000000
    and ex1, ex4
    lsr ex1, 24
    lsr ex4, 8
    and ex2, ex4
    lsr ex2, 16
    lsr ex4, 8
    and ex3, ex4
    lsr ex3, 8
    add.dw ex3, 2000
    ldi.b xl4, 0x0A
    str.b xl4, [0x00020018]
    call dw2d
    ldi.b xl4, 0x2E
    str.b xl4, [0x00020018]
    copy ex1, ex2
    call dw2d
    str.b xl4, [0x00020018]
    copy ex1, ex3
    call dw2d
    ldi.b xl4, 0x0A
    str.b xl4, [0x00020018]
    pop ex4
    pop ex3
    pop ex2
    pop ex1
    ret

cmd_time:
    push ex1
    push ex2
    push ex3

    ldi.b xl4, 0x0A
    str.b xl4, [0x00020018]
    lod.dw ex1, [0x00020021]
    copy ex2, ex1
    ldi.dw ex3, 0x00FF0000
    and ex1, ex3
    lsr ex1, 16
    lsl ex3, 8
    and ex2, ex3
    lsr ex2, 24
    call dw2d
    ldi.b xl4, 0x3A
    str.b xl4, [0x00020018]
    copy ex1, ex2
    call dw2d
    ldi.b xl4, 0x0A
    str.b xl4, [0x00020018]
    pop ex3
    pop ex2
    pop ex1
    ret

cmd_dtime:
    push ex1
    call cmd_date
    lod.dw ex1, [0x0002006C]
    dec ex1
    str.dw ex1, [0x0002006C]
    call cmd_time
    pop ex1
    ret

cmd_run:
    push fl
    push ix
    push a0
    push ex1
    xor ex7, ex7

    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x01
    jmp.ls cmd_run_034
    lod.dw ix, [0x00082604]
    lod.dw a0, [0x00082808]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_run_001
    cmp.b xl7, 14
    jmp.eq cmd_run_014
    cmp.b xl7, 33
    jmp.eq cmd_run_033
    cmp.b xl7, 35
    jmp.eq cmd_run_035
    cmp.b xl7, 36
    jmp.eq cmd_run_036
    cmp.b xl7, 52
    jmp.eq cmd_run_052
    cmp.b xl7, 53
    jmp.eq cmd_run_053
    cmp.b xl7, 54
    jmp.eq cmd_run_054
cmd_run_end:
    pop ex1
    pop a0
    pop ix
    pop fl
    ret
cmd_run_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_run_end
cmd_run_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_run_end
cmd_run_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_run_end
cmd_run_033:
    ldi.dw ix, out_of_memory
    call print
    jmp cmd_run_end
cmd_run_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_run_end
cmd_run_036:
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_run_end
cmd_run_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_run_end
cmd_run_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_run_end
cmd_run_054:
    ldi.dw ix, non_executable
    call print
    jmp cmd_run_end

cmd_make:
    push fl
    push ex1
    push ix
    push a0

    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x00
    jmp.eq cmd_make_034
    lod.dw ix, [0x00082604]
    lod.dw a0, [0x00082830]
    callr a0
    cmp.b xl7, 9
    jmp.eq cmd_make_009
    cmp.b xl7, 14
    jmp.eq cmd_make_014
    cmp.b xl7, 35
    jmp.eq cmd_make_035
    cmp.b xl7, 36
    jmp.eq cmd_make_036
    cmp.b xl7, 52
    jmp.eq cmd_make_052
    cmp.b xl7, 53
    jmp.eq cmd_make_053
cmd_make_end:
    pop a0
    pop ix
    pop ex1
    pop fl
    ret
cmd_make_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_make_end
cmd_make_009:
    ldi.b xl7, 9
    ldi.dw ix, file_exist
    call print
    jmp cmd_make_end
cmd_make_014:
    ldi.b xl7, 14
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_make_end
cmd_make_035:
    ldi.b xl7, 35
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_make_end
cmd_make_036:
    ldi.b xl7, 36
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_make_end
cmd_make_052:
    ldi.b xl7, 52
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_make_end
cmd_make_053:
    ldi.b xl7, 53
    ldi.dw ix, long_path
    call print
    jmp cmd_make_end

cmd_delete:
    push fl
    push ex1
    push ix
    push a0

    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x00
    jmp.eq cmd_delete_034
    lod.dw ix, [0x00082604]
    lod.dw a0, [0x00082834]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_delete_001
    cmp.b xl7, 2
    jmp.eq cmd_delete_002
    cmp.b xl7, 14
    jmp.eq cmd_delete_014
    cmp.b xl7, 35
    jmp.eq cmd_delete_035
    cmp.b xl7, 36
    jmp.eq cmd_delete_036
    cmp.b xl7, 52
    jmp.eq cmd_delete_052
    cmp.b xl7, 53
    jmp.eq cmd_delete_053

cmd_delete_end:
    pop a0
    pop ix
    pop ex1
    pop fl
    ret

cmd_delete_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_delete_end
cmd_delete_001:
    ldi.b xl7, 1
    ldi.dw ix, file_not_found
    call print
    jmp cmd_delete_end
cmd_delete_002:
    ldi.b xl7, 2
    ldi.dw ix, no_access
    call print
    jmp cmd_delete_end
cmd_delete_014:
    ldi.b xl7, 14
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_delete_end
cmd_delete_035:
    ldi.b xl7, 35
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_delete_end
cmd_delete_036:
    ldi.b xl7, 36
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_delete_end
cmd_delete_052:
    ldi.b xl7, 52
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_delete_end
cmd_delete_053:
    ldi.b xl7, 53
    ldi.dw ix, long_path
    call print
    jmp cmd_delete_end

cmd_xdel:
    ret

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
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x00
    jmp.eq cmd_cd_034
    lod.dw ix, [0x00082604]
    lod.dw a0, [0x00082828]
    callr a0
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
    ldi.dw ix, file_not_found
    call print
    ldi.b xl7, 0x01
    jmp cmd_cd_end
cmd_cd_034:
    ldi.dw ix, invalid_parameter
    call print
    ldi.b xl7, 0x22
    jmp cmd_cd_end
cmd_cd_014:
    ldi.dw ix, dir_not_found
    call print
    ldi.b xl7, 0x0E
    jmp cmd_cd_end
cmd_cd_035:
    ldi.dw ix, invalid_path_format
    call print
    ldi.b xl7, 35
    jmp cmd_cd_end
cmd_cd_036:
    ldi.dw ix, invalid_drive
    call print
    ldi.b xl7, 36
    jmp cmd_cd_end
cmd_cd_052:
    ldi.dw ix, unknown_fs
    call print
    ldi.b xl7, 52
    jmp cmd_cd_end
cmd_cd_053:
    ldi.dw ix, long_path
    call print
    ldi.b xl7, 53
    jmp cmd_cd_end

cmd_dir:
	push fl
	push ix
	push iy
	push a0
	push a1
	push ex1
	push ex2
	push ex3
	push ex4
	push ex5
	push ex6
	xor ex7, ex7
	xor ex4, ex4
	xor ex5, ex5
	xor ex2, ex2
	lod.b xl2, [0x00082640]
	cmp ex2, r0
	jmp.eq cmd_dir_load
	ldi.dw iy, 0x00082604
cmd_dir_arg_loop:
	lod.dw ix, [iy]
	lod.b xl1, [ix]
	cmp.b xl1, 0x2D
	jmp.ne cmd_dir_arg_path
	lod.b xl1, [ix+1]
	cmp.b xl1, 0x50
	jmp.eq cmd_dir_arg_flag
	cmp.b xl1, 0x70
	jmp.ne cmd_dir_arg_path
cmd_dir_arg_flag:
	lod.b xl1, [ix+2]
	cmp.b xl1, 0x00
	jmp.ne cmd_dir_arg_path
	ldi.dw ex4, 1
	jmp cmd_dir_arg_next
cmd_dir_arg_path:
	copy ex5, ix
cmd_dir_arg_next:
	add.dw iy, 4
	dec ex2
	jmp.nz cmd_dir_arg_loop
cmd_dir_load:
	cmp ex5, r0
	jmp.eq cmd_dir_current
	copy ix, ex5
	ldi.dw iy, 0x000A3000
	lod.dw a0, [0x00082868]
	callr a0
	cmp.b xl7, 1
	jmp.eq cmd_dir_014
	cmp.b xl7, 14
	jmp.eq cmd_dir_014
	cmp.b xl7, 35
	jmp.eq cmd_dir_035
	cmp.b xl7, 36
	jmp.eq cmd_dir_036
	cmp.b xl7, 52
	jmp.eq cmd_dir_052
	cmp.b xl7, 53
	jmp.eq cmd_dir_053
	cmp.b xl7, 0x00
	jmp.ne cmd_dir_end
	jmp cmd_dir_print
cmd_dir_current:
	ldi.dw ix, 0x00080000
	ldi.dw iy, 0x000A3000
	xor a0, a0
	ldi.dw ex2, 4096
cmd_dir_current_l:
	lod.b xl1, [ix:a0]
	str.b xl1, [iy:a0]
	inc a0
	dec ex2
	jmp.nz cmd_dir_current_l
cmd_dir_print:
	ldi.dw ix, dir_header
	call print
	ldi.dw iy, 0x000A3000
	ldi.dw ex3, 128
	xor ex6, ex6
cmd_dir_rec:
	lod.b xl1, [iy]
	cmp.b xl1, 0x00
	jmp.eq cmd_dir_rec_empty
	xor a0, a0
	ldi.dw a1, 8
cmd_dir_name_l:
	lod.b xl1, [iy:a0]
	str.b xl1, [0x00020018]
	inc a0
	dec a1
	jmp.nz cmd_dir_name_l
	ldi.b xl1, 10
	str.b xl1, [0x00020068]
	ldi.dw a0, 8
	ldi.dw a1, 4
cmd_dir_ext_l:
	lod.b xl1, [iy:a0]
	str.b xl1, [0x00020018]
	inc a0
	dec a1
	jmp.nz cmd_dir_ext_l
	lod.b xl1, [iy+31]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne cmd_dir_size
	ldi.b xl1, 14
	str.b xl1, [0x00020068]
	ldi.dw ix, cmd_dir_dirmark
	call print
cmd_dir_size:
	ldi.b xl1, 22
	str.b xl1, [0x00020068]
	lod.dw ex1, [iy+16]
	lsl ex1, 2
	call dw2d
	ldi.b xl7, 0x4B
	str.b xl7, [0x00020018]
	ldi.b xl1, 35
	str.b xl1, [0x00020068]
	ldi.b xl7, 0x30
	str.b xl7, [0x00020018]
	ldi.b xl7, 0x78
	str.b xl7, [0x00020018]
	lod.b xl1, [iy+31]
	call h2a
	ldi.b xl7, 0x0A
	str.b xl7, [0x00020018]
	inc ex6
	add.dw iy, 32
	dec ex3
	cmp ex3, r0
	jmp.eq cmd_dir_end
	cmp ex4, r0
	jmp.eq cmd_dir_rec
	copy ex1, ex6
	rem.dw ex1, 16
	cmp ex1, r0
	jmp.ne cmd_dir_rec
	ldi.dw ix, help_press
	call print
	push ex7
	call wait_key
	pop ex7
	jmp cmd_dir_rec
cmd_dir_rec_empty:
	add.dw iy, 32
	dec ex3
	cmp ex3, r0
	jmp.eq cmd_dir_end
	jmp cmd_dir_rec
cmd_dir_end:
	pop ex6
	pop ex5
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
cmd_dir_014:
	ldi.dw ix, dir_not_found
	call print
	ldi.b xl7, 0x0E
	jmp cmd_dir_end
cmd_dir_035:
	ldi.dw ix, invalid_path_format
	call print
	ldi.b xl7, 0x23
	jmp cmd_dir_end
cmd_dir_036:
	ldi.dw ix, invalid_drive
	call print
	ldi.b xl7, 0x24
	jmp cmd_dir_end
cmd_dir_052:
	ldi.dw ix, unknown_fs
	call print
	ldi.b xl7, 0x34
	jmp cmd_dir_end
cmd_dir_053:
	ldi.dw ix, long_path
	call print
	ldi.b xl7, 0x35
	jmp cmd_dir_end

cmd_mkdir:
    push fl
    push ex1
    push ix
    push a0

    xor ex1, ex1
    xor ex7, ex7

    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x01
    jmp.ls cmd_mkdir_034

    lod.dw ix, [0x00082604]
    lod.dw a0, [0x00082850]
    callr a0
    cmp.b xl7, 9
    jmp.eq cmd_mkdir_009
    cmp.b xl7, 3
    jmp.eq cmd_mkdir_003
    cmp.b xl7, 10
    jmp.eq cmd_mkdir_010
    cmp.b xl7, 14
    jmp.eq cmd_mkdir_014
    cmp.b xl7, 35
    jmp.eq cmd_mkdir_035
    cmp.b xl7, 36
    jmp.eq cmd_mkdir_036
    cmp.b xl7, 37
    jmp.eq cmd_mkdir_037
    cmp.b xl7, 52
    jmp.eq cmd_mkdir_052
    cmp.b xl7, 53
    jmp.eq cmd_mkdir_053

cmd_mkdir_end:
    pop a0
    pop ix
    pop ex1
    pop fl
    ret
cmd_mkdir_034:
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_mkdir_end
cmd_mkdir_009:
    ldi.dw ix, file_exist
    call print
    jmp cmd_mkdir_end
cmd_mkdir_003:
    ldi.dw ix, disk_full
    call print
    jmp cmd_mkdir_end
cmd_mkdir_010:
    ldi.dw ix, dir_full
    call print
    jmp cmd_mkdir_end
cmd_mkdir_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_mkdir_end
cmd_mkdir_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_mkdir_end
cmd_mkdir_036:
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_mkdir_end
cmd_mkdir_037:
    ldi.dw ix, invalid_name
    call print
    jmp cmd_mkdir_end
cmd_mkdir_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_mkdir_end
cmd_mkdir_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_mkdir_end

cmd_rmdir:
    push ex1
    push ix
    push a0
    xor ex7, ex7

    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x01
    jmp.ls cmd_rmdir_034

    lod.dw ix, [0x00082604]
    lod.dw a0, [0x00082838]
    callr a0

    cmp.b xl7, 2
    jmp.eq cmd_rmdir_002
    cmp.b xl7, 14
    jmp.eq cmd_rmdir_014
    cmp.b xl7, 15
    jmp.eq cmd_rmdir_015
    cmp.b xl7, 35
    jmp.eq cmd_rmdir_035
    cmp.b xl7, 36
    jmp.eq cmd_rmdir_036
    cmp.b xl7, 52
    jmp.eq cmd_rmdir_052
    cmp.b xl7, 53
    jmp.eq cmd_rmdir_053
    cmp.b xl6, 0x00
    jmp.ne cmd_rmdir_end
cmd_rmdir_end:
    pop a0
    pop ix
    pop ex1
    ret
cmd_rmdir_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_rmdir_end
cmd_rmdir_002:
    ldi.b xl7, 2
    ldi.dw ix, no_access
    call print
    jmp cmd_rmdir_end
cmd_rmdir_014:
    ldi.b xl7, 14
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_rmdir_end
cmd_rmdir_015:
    ldi.b xl7, 15
    ldi.dw ix, dir_contains_files
    call print
    jmp cmd_rmdir_end
cmd_rmdir_035:
    ldi.b xl7, 35
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_rmdir_end
cmd_rmdir_036:
    ldi.b xl7, 36
    ldi.dw ix, invalid_drivess
    call print
    jmp cmd_rmdir_end
cmd_rmdir_052:
    ldi.b xl7, 52
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_rmdir_end
cmd_rmdir_053:
    ldi.b xl7, 52
    ldi.dw ix, long_path
    call print
    jmp cmd_rmdir_end

cmd_rename:
    push fl
    push a0
    push ix
    push iy
    push ex1
    xor ex7, ex7

    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02 
    jmp.ls cmd_rename_034
    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    lod.dw a0, [0x0008283C]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_rename_001
    cmp.b xl7, 2
    jmp.eq cmd_rename_002
    cmp.b xl7, 9
    jmp.eq cmd_rename_009
    cmp.b xl7, 11
    jmp.eq cmd_rename_011
    cmp.b xl7, 12
    jmp.eq cmd_rename_012
    cmp.b xl7, 14
    jmp.eq cmd_rename_014
    cmp.b xl7, 16
    jmp.eq cmd_rename_016
    cmp.b xl7, 35
    jmp.eq cmd_rename_035
    cmp.b xl7, 36
    jmp.eq cmd_rename_036
    cmp.b xl7, 37
    jmp.eq cmd_rename_037
    cmp.b xl7, 52
    jmp.eq cmd_rename_052
    cmp.b xl7, 53
    jmp.eq cmd_rename_053

cmd_rename_end:
    pop ex1
    pop iy
    pop ix
    pop a0
    pop fl
    ret
cmd_rename_034:
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_rename_end
cmd_rename_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_rename_end
cmd_rename_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_rename_end
cmd_rename_009:
    ldi.dw ix, file_exist
    call print
    jmp cmd_rename_end
cmd_rename_011:
    jmp cmd_rename_end
cmd_rename_012:
    jmp cmd_rename_end
cmd_rename_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_rename_end
cmd_rename_016:
    ldi.dw ix, chain_damaged
    call print
    jmp cmd_rename_end
cmd_rename_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_rename_end:
cmd_rename_036:
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_rename_end
cmd_rename_037:
    ldi.dw ix, invalid_name
    call print
    jmp cmd_rename_end
cmd_rename_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_rename_end
cmd_rename_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_rename_end

cmd_rdir:
    push fl
    push a0
    push ix
    push iy
    push ex1
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02 
    jmp.ls cmd_rdir_034
    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    lod.dw a0, [0x00082870]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_rdir_001
    cmp.b xl7, 2
    jmp.eq cmd_rdir_002
    cmp.b xl7, 9
    jmp.eq cmd_rdir_009
    cmp.b xl7, 11
    jmp.eq cmd_rdir_011
    cmp.b xl7, 12
    jmp.eq cmd_rdir_012
    cmp.b xl7, 14
    jmp.eq cmd_rdir_014
    cmp.b xl7, 35
    jmp.eq cmd_rdir_035
    cmp.b xl7, 36
    jmp.eq cmd_rdir_036
    cmp.b xl7, 37
    jmp.eq cmd_rdir_037
    cmp.b xl7, 52
    jmp.eq cmd_rdir_052
    cmp.b xl7, 53
    jmp.eq cmd_rdir_053
cmd_rdir_end:
    pop ex1
    pop iy
    pop ix
    pop a0
    pop fl
    ret
cmd_rdir_034:
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_rdir_end
cmd_rdir_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_rdir_end
cmd_rdir_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_rdir_end
cmd_rdir_009:
    ldi.dw ix, file_exist
    call print
    jmp cmd_rdir_end
cmd_rdir_011:
    jmp cmd_rdir_end
cmd_rdir_012:
    jmp cmd_rdir_end
cmd_rdir_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_rdir_end
cmd_rdir_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_rdir_end:
cmd_rdir_036:
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_rdir_end
cmd_rdir_037:
    ldi.dw ix, invalid_name
    call print
    jmp cmd_rdir_end
cmd_rdir_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_rdir_end
cmd_rdir_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_rdir_end

cmd_copy:
    push fl
    push a0
    push ix
    push iy
    push ex1
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02
    jmp.ls cmd_copy_034
    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    lod.dw a0, [0x00082844]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_copy_001
    cmp.b xl7, 2
    jmp.eq cmd_copy_002
    cmp.b xl7, 3
    jmp.eq cmd_copy_003
    cmp.b xl7, 9
    jmp.eq cmd_copy_009
    cmp.b xl7, 10
    jmp.eq cmd_copy_010
    cmp.b xl7, 11
    jmp.eq cmd_copy_011
    cmp.b xl7, 12
    jmp.eq cmd_copy_012
    cmp.b xl7, 14
    jmp.eq cmd_copy_014
    cmp.b xl7, 35
    jmp.eq cmd_copy_035
    cmp.b xl7, 36
    jmp.eq cmd_copy_036
    cmp.b xl7, 37
    jmp.eq cmd_copy_037
    cmp.b xl7, 52
    jmp.eq cmd_copy_052
    cmp.b xl7, 53
    jmp.eq cmd_copy_053
cmd_copy_end:
    pop ex1
    pop iy
    pop ix
    pop a0
    pop fl
    ret
cmd_copy_034:
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_copy_end
cmd_copy_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_copy_end
cmd_copy_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_copy_end
cmd_copy_003:
    ldi.dw ix, disk_full
    call print
    jmp cmd_copy_end
cmd_copy_009:
    ldi.dw ix, file_exist
    call print
    jmp cmd_copy_end
cmd_copy_010:
    ldi.dw ix, dir_full
    call print
    jmp cmd_copy_end
cmd_copy_011:
    ldi.dw ix, long_name
    call print
    jmp cmd_copy_end
cmd_copy_012:
    ldi.dw ix, long_ext
    call print
    jmp cmd_copy_end
cmd_copy_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_copy_end
cmd_copy_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_copy_end
cmd_copy_036:
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_copy_end
cmd_copy_037:
    ldi.dw ix, invalid_name
    call print
    jmp cmd_copy_end
cmd_copy_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_copy_end
cmd_copy_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_copy_end

cmd_xcopy:
    ret

cmd_mode:
    push fl
    push ix
    push ex1
    push ex2
    xor ex2, ex2
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x01
    jmp.ls cmd_mode_034
    ldi.w x2, 0x0F0F
    lod.dw ix, [0x00082604]
    lod.w x1, [ix]
    cmp.w x1, 0x3031
    jmp.eq cmd_mode_050
    cmp.w x1, 0x3230
    jmp.eq cmd_mode_050
    cmp.w x1, 0x3231
    jmp.eq cmd_mode_050
    cmp.w x1, 0x3232
    jmp.eq cmd_mode_050
    cmp.w x1, 0x3233
    jmp.eq cmd_mode_050
    cmp.w x1, 0x3234
    jmp.eq cmd_mode_050
    and x1, x2
    copy xl2, xl1
    lsr x1, 4
    or xl1, xl2
    str.b xl1, [0x0002001A]
    jmp init

cmd_mode_end:
    pop ex2
    pop ex1
    pop ix
    pop fl
    ret
cmd_mode_034:
    ldi.dw ix, invalid_parameter
    ldi.b xl7, 0x22
    call print
    jmp cmd_mode_end
cmd_mode_050:
    ldi.dw ix, wrong_mode
    ldi.b xl7, 0x32
    call print
    jmp cmd_mode_end

cmd_color:
    push ix
    push ex1
    push ex2
    push ex3
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x01
    jmp.ls cmd_color_034
    xor ex1, ex1
    lod.dw ix, [0x00082604]
    lod.w x1, [ix]
    copy x2, x1
    ldi.w x3, 0x00FF
    and x1, x3
    lsl x3, 8
    and x2, x3
    cmp.b xl1, 0x30
    jmp.ls cmd_color_034
    cmp.b xl1, 0x41
    jmp.ge cmd_color_ln
    cmp.b xl1, 0x3A
    jmp.ge cmd_color_034
    sub.b xl1, 0x30
    jmp cmd_color_chhn
cmd_color_ln:
    sub.b xl1, 0x37
    cmp.b xl1, 0x10
    jmp.ls cmd_color_chhn
    sub.b xl1, 0x20
    cmp.b xl1, 0x10
    jmp.ls cmd_color_chhn
    copy xl3, xl1
    sub.b xl3, 0x0F
    sub xl1, xl3
cmd_color_chhn:
    cmp.w x2, 0x3000
    jmp.ls cmd_color_034
    cmp.w x2, 0x4100
    jmp.ge cmd_color_gn
    cmp.w x2, 0x3A00
    jmp.ge cmd_color_034
    sub.w x2, 0x3000
    jmp cmd_color_chhne
cmd_color_gn:
    sub.w x2, 0x3700
    cmp.w x2, 0x1000
    jmp.ls cmd_color_chhne
    sub.w x2, 0x2000
    cmp.w x2, 0x1000
    jmp.ls cmd_color_chhne
    copy x3, x2
    lsr x3, 8
    lsr x2, 8
    sub.b xl3, 0x0F
    sub x2, x3
    lsl x2, 8
cmd_color_chhne:
    lsr x2, 4
    or xl1, xl2
    str.b xl1, [0x0002001B]
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    ldi.b xl1, 0x02
    str.b xl1, [0x00020019]
    ldi.b xl1, 0x04
    str.b xl1, [0x00020019]
cmd_color_end:
    pop ex3
    pop ex2
    pop ex1
    pop ix
    ret
cmd_color_034:
    ldi.dw ix, invalid_parameter
    ldi.b xl7, 0x22
    call print
    jmp cmd_color_end

    ; a0 = source address
    ; a1 = amount of bytes
cmd_dump:
    push iy
    push ix
    push a3
    push a2
    push a1
    push a0
    push ex1
    push ex7
    push ex5
    push ex6
    xor a0, a0
    xor a1, a1
    xor ex7, ex7
    lod.b xl1, [0x0002001A]
    cmp.b xl1, 0x10
    jmp.eq cmd_dump_050
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x01
    jmp.ls cmd_dump_034
    jmp.gr cmd_dump_skip0
    ldi.dw a1, 256
cmd_dump_skip0:
    ldi.dw ix, dump_hex
    call print
    ldi.b xl7, 0x3D
    ldi.b xl6, 49
    call print_unary
    ldi.b xl7, 0x20
    str.b xl7, [0x00020018]
    str.b xl7, [0x00020018]
    str.b xl7, [0x00020018]
    ldi.b xl7, 0x2D
    ldi.b xl6, 18
    call print_unary
    ldi.b xl7, 0x0A
    str.b xl7, [0x00020018]
    ldi.b xl7, 0x20
    ldi.b xl6, 0x0A
    cmp a1, r0
    jmp.ne cmd_dump_ctr_end
    lod.dw ix, [0x00082608]
cmd_dump_ctr:
    lod.b xl1, [ix]
    cmp.b xl1, 0x00
    jmp.eq cmd_dump_ctr_end
    cmp.b xl1, 0x30
    jmp.ls cmd_dump_034
    cmp.b xl1, 0x39
    jmp.gr cmd_dump_034
    sub.b xl1, 0x30
    mul.dw a1, 10
    add a1, xl1
    inc ix
    jmp cmd_dump_ctr
cmd_dump_ctr_end:
    cmp a1, r0
    jmp.eq cmd_dump_034
    lod.dw ix, [0x00082604]
    copy iy, ix
cmd_dump_u2l:
    lod.b xl1, [ix]
    cmp.b xl1, 0x00
    jmp.eq cmd_dump_u2l_end
    cmp.b xl1, 0x7A
    jmp.gr cmd_dump_034
    cmp.b xl1, 0x61
    jmp.ls cmd_dump_u2l_skip
    sub.b xl1, 0x20
    str.b xl1, [ix]
cmd_dump_u2l_skip:
    inc ix
    jmp cmd_dump_u2l
cmd_dump_u2l_end:
    copy ix, iy
    lod.b xl1, [ix+1]
    cmp.b xl1, 0x58
    jmp.ne cmd_dump_base
    inc ix
    inc ix
cmd_dump_base:
    lod.b xl1, [ix]
    cmp.b xl1, 0x00
    jmp.eq cmd_dump_base_end
    cmp.b xl1, 0x48
    jmp.eq cmd_dump_base_end
    cmp.b xl1, 0x30
    jmp.ls cmd_dump_034
    cmp.b xl1, 0x46
    jmp.gr cmd_dump_034
    cmp.b xl1, 0x39
    jmp.gr cmd_dump_base_skip0
    lsl a0, 4
    sub.b xl1, 0x30
    or a0, xl1
    jmp cmd_dump_base_skip1
cmd_dump_base_skip0:
    lsl a0, 4
    sub.b xl1, 0x37
    or a0, xl1
cmd_dump_base_skip1:
    inc ix
    jmp cmd_dump_base
cmd_dump_base_end:
    ldi.dw ex5, 16
    ldi.dw a3, 53
cmd_dump_view:
    str.b xl7, [0x00020018]
    lod.b xl1, [a0]
    lod.dw a2, [0x00020068]
    str.dw a3, [0x00020068]
    cmp.b xl1, 0x7F
    jmp.eq cmd_dump_chkchar
    cmp.b xl1, 0x00
    jmp.eq cmd_dump_chkchar
    cmp.b xl1, 0x08
    jmp.eq cmd_dump_chkchar
    cmp.b xl1, 0x0A
    jmp.eq cmd_dump_chkchar
    cmp.b xl1, 0x0D
    jmp.eq cmd_dump_chkchar
    str.b xl1, [0x00020018]
cmd_dump_view_ret:
    inc a3 
    str.dw a2, [0x00020068]
    call h2a
    dec ex5
    call cmd_dump_chkline
    inc a0
    dec a1
    jmp.nz cmd_dump_view
cmd_dump_end:
    str.b xl7, [0x00020018]
    pop ex6
    pop ex5
    pop ex7
    pop ex1
    pop a0
    pop a1
    pop a2
    pop a3
    pop ix
    pop iy
    ret
cmd_dump_050:
    ldi.b xl7, 50
    ldi.dw ix, wrong_mode
    call print
    jmp cmd_dump_end
cmd_dump_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_dump_end
cmd_dump_chkline:
    cmp.b xl5, 0x00
    jmp.ne cmd_dump_chkline_skip
    str.b xl6, [0x00020018]
    ldi.dw ex5, 16
    ldi.dw a3, 53
cmd_dump_chkline_skip:
    ret
cmd_dump_chkchar:
    push ex1
    ldi.b xl1, 0x2E
    str.b xl1, [0x00020018]
    pop ex1
    jmp cmd_dump_view_ret

cmd_replace:
    push fl
    push ix
    push iy
    push a0
    push ex1
    xor ex7, ex7

    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02
    jmp.ls cmd_replace_034

    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    lod.dw a0, [0x00082848]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_replace_001
    cmp.b xl7, 2
    jmp.eq cmd_replace_002
    cmp.b xl7, 3
    jmp.eq cmd_replace_003
    cmp.b xl7, 14
    jmp.eq cmd_replace_014
    cmp.b xl7, 16
    jmp.eq cmd_replace_016
    cmp.b xl7, 35
    jmp.eq cmd_replace_035
    cmp.b xl7, 36
    jmp.eq cmd_replace_036
    cmp.b xl7, 52
    jmp.eq cmd_replace_052
    cmp.b xl7, 53
    jmp.eq cmd_replace_053
cmd_replace_end:
    pop ex1
    pop a0
    pop iy
    pop ix
    pop fl
    ret
cmd_replace_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_replace_end
cmd_replace_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_replace_end
cmd_replace_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_replace_end
cmd_replace_003:
    ldi.dw ix, disk_full
    call print
    jmp cmd_replace_end
cmd_replace_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_replace_end
cmd_replace_016:
    ldi.dw ix, chain_damaged
    call print
    jmp cmd_replace_end
cmd_replace_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_replace_end
cmd_replace_036:
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_replace_end
cmd_replace_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_replace_end
cmd_replace_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_replace_end

cmd_debug:
    ret

cmd_config:
    push ix
    push a0
    push ex7
    push ex6
    ldi.dw a0, 0x00020018
    ldi.dw ix, config_header
    call print
    ldi.b xl7, 0x3D
    ldi.dw ex6, 24
    call print_unary
    ldi.b xl7, 0x0A
    str.b xl7, [a0]
    ldi.dw ix, config_dosver
    call print
    ldi.dw ix, 0x00000010
    call print
    str.b xl7, [0x00020018]
    ldi.dw ix, config_curdisk
    call print
    lod.dw ex6, [0x00020116]
    add.b xl6, 0x41
    str.b xl6, [a0]
    str.b xl7, [a0]
    pop ex6
    pop ex7
    pop a0
    pop ix
    ret

cmd_dskinfo:
    push fl
    push a0
    push ix
    push ex7
    push ex6
    push ex2
    push ex1
    push ex3
    push ex4
    ldi.dw ix, dskinfo_listing
    call print
    ldi.b xl7, 0x3D
    ldi.b xl6, 40
    call print_unary
    ldi.dw ix, dskinfo_header
    call print
    xor ex3, ex3
    ldi.dw ex7, 16
    lod.dw ex4, [0x00020116]
cmd_dskinfo_l:
    str.dw ex3, [0x00020116]
    push ex7
    push ex6
    lod.dw ex7, [0x00020100]
    xor ex6, ex6
    inc ex6
    and ex7, ex6
    cmp ex7, ex6
    pop ex6
    pop ex7
    jmp.ne cmd_dskinfo_skip2
    copy ex2, ex3
    add.b xl2, 0x41
    str.b xl2, [0x00020018]
    ldi.b xl2, 0x3A
    str.b xl2, [0x00020018]
    push ex7
    ldi.b xl7, 0x20
    ldi.b xl6, 5
    call print_unary
    pop ex7
    push ex7
    lod.dw ex7, [0x00020068]
    add.dw ex7, 12
    lod.dw ex1, [0x00020118]
    call dw2d
    str.dw ex7, [0x00020068]
    pop ex7
    ldi.dw ix, 0x000A3C00
    push ex2
    push ex3
    xor ex2, ex2
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00030104]
    callr a0
    pop ex3
    pop ex2
    ldi.dw ix, 0x000A3C00
    lod.dw ex1, [ix+4]
    push ex7 
    lod.dw ex7, [0x00020068]
    cmp.dw ex1, 0x9B010000
    jmp.eq cmd_dskinfo_dwfs1
    cmp ex1, r0
    jmp.eq cmd_dskinfo_nonfs
    jmp cmd_dskinfo_unkfs
cmd_dskinfo_dwfs1:
    ldi.dw ix, dskinfo_dwfs1
    call print
    jmp cmd_dskinfo_skip0
cmd_dskinfo_nonfs:
    ldi.dw ix, dskinfo_nonfs
    call print
    jmp cmd_dskinfo_skip0
cmd_dskinfo_unkfs:
    ldi.dw ix, dskinfo_unkfs
    call print
cmd_dskinfo_skip0:
    add.dw ex7, 8
    str.dw ex7, [0x00020068]
    pop ex7
    ldi.dw ix, 0x000A3C00
    lod.dw ex1, [ix]
    cmp.dw ex1, 0xB007AB1E
    jmp.ne cmd_dskinfo_skip1
    ldi.dw ix, dskinfo_bootable
    call print
cmd_dskinfo_skip1:
    ldi.b xl1, 0x0A
    str.b xl1, [0x00020018]
cmd_dskinfo_skip2:
    inc ex3
    dec ex7
    jmp.nz cmd_dskinfo_l
    str.dw ex4, [0x00020116]
    pop ex4
    pop ex3
    pop ex1
    pop ex2
    pop ex6
    pop ex7
    pop ix
    pop a0
    pop fl
    ret

cmd_memmap:
    push ix
    push ex1
    push ex7
    push ex6
    ldi.dw ix, config_memmap
    call print
    ldi.b xl7, 0x3D
    ldi.b xl6, 12
    call print_unary
    ldi.dw ix, config_bios
    call print
    pop ex6
    pop ex7
    pop ex1
    pop ix
    ret

cmd_disk:
    push fl
    push ex1
    push iy
    push a0
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x01
    jmp.ls cmd_disk_034
    lod.dw iy, [0x00082604]
    lod.dw a0, [0x00082864]
    callr a0
    cmp.b xl7, 0x24
    jmp.eq cmd_disk_036
    cmp.b xl7, 0x34
    jmp.eq cmd_disk_052
    str.b r0, [0x00082000]
    str.b r0, [0x0008265E]
cmd_disk_end:
    pop a0
    pop iy
    pop ex1
    pop fl
    ret
cmd_disk_034:
    ldi.dw ix, invalid_parameter
    call print
    ldi.b xl7, 0x22
    jmp cmd_disk_end
cmd_disk_036:
    ldi.dw ix, invalid_drive
    call print
    jmp cmd_disk_end
cmd_disk_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_disk_end

cmd_charmap:
    push ex4
    push ex3
    push ex2
    push ex1
    xor ex1, ex1
    xor ex2, ex2
    xor ex4, ex3
    ldi.b xl2, 0xFF
    ldi.b xl4, 0x10
    ldi.b xl1, 0x0A
    str.b xl1, [0x00020018]
    ldi.b xl1, 0x00
    ldi.b xl3, 0x20
cmd_charmap_l:
    cmp.b xl1, 0x08
    jmp.eq cmd_charmap_skip0
    cmp.b xl1, 0x0A
    jmp.eq cmd_charmap_skip0
    cmp.b xl1, 0x0D
    jmp.eq cmd_charmap_skip0
    cmp.b xl1, 0x7F
    jmp.eq cmd_charmap_skip0
    cmp.b xl1, 0xFF
    jmp.eq cmd_charmap_skip0
    str.b xl1, [0x00020018]
cmd_charmap_l_ret:
    str.b xl3, [0x00020018]
    dec xl2
    jmp.z cmd_charmap_end
    inc xl1
    dec xl4
    jmp.nz cmd_charmap_l
    push ex1
    ldi.b xl1, 0x0A
    str.b xl1, [0x00020018]
    pop ex1
    ldi.b xl4, 0x10
    jmp cmd_charmap_l
cmd_charmap_end:
    ldi.b xl1, 0x0A
    str.b xl1, [0x00020018]
    pop ex1
    pop ex2
    pop ex3
    pop ex4
    ret
cmd_charmap_skip0:
    str.b xl3, [0x00020018]
    jmp cmd_charmap_l_ret

cmd_shutdown:
    lod.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.dw a0, [0x00060068]
    callr a0
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    ldi.dw ix, shutdown_msg
    call print
    halt

cmd_reboot:
    lod.dw ex2, [0x00060098]
    ldi.dw ix, 0x00080000
    xor ex3, ex3
    inc ex3
    lod.dw a0, [0x00060164]
    callr a0
    lod.dw a0, [0x00060068]
    callr a0
    ldi.b xl1, 0x01
    str.b xl1, [0x00020019]
    ldi.dw ix, shutdown_msg
    jmpr r0

cmd_rmattr:
    push fl
    push ix
    push iy
    push ex1
    push ex2
    push ex3
    push a0
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02
    jmp.ls cmd_rmattr_034
    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    ldi.dw ex3, 8
    xor ex1, ex1
    xor ex2, ex2
    xor a0, a0
cmd_rmattr_l:
    lod.b xl2, [iy:a0]
    cmp.b xl2, 0x30
    jmp.ls cmd_rmattr_034
    cmp.b xl2, 0x31
    jmp.gr cmd_rmattr_034
    sub.b xl2, 0x30
    lsl ex1, 1
    or ex1, ex2
    inc a0
    dec ex3
    jmp.nz cmd_rmattr_l
    lod.dw a0, [0x00082880]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_rmattr_001
    cmp.b xl7, 2
    jmp.eq cmd_rmattr_002
    cmp.b xl7, 14
    jmp.eq cmd_rmattr_014
    cmp.b xl7, 35
    jmp.eq cmd_rmattr_035
    cmp.b xl7, 36
    jmp.eq cmd_rmattr_036
    cmp.b xl7, 52
    jmp.eq cmd_rmattr_052
    cmp.b xl7, 53
    jmp.eq cmd_rmattr_053
cmd_rmattr_end:
    pop a0
    pop ex3
    pop ex2
    pop ex1
    pop iy
    pop ix
    pop fl
    ret
cmd_rmattr_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_rmattr_end
cmd_rmattr_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_rmattr_end
cmd_rmattr_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_rmattr_end
cmd_rmattr_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_rmattr_end
cmd_rmattr_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_rmattr_end
cmd_rmattr_036:
    ldi.dw ix, invalid_disk
    call print
    jmp cmd_rmattr_end
cmd_rmattr_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_rmattr_end
cmd_rmattr_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_rmattr_end

cmd_sattr:
    push fl
    push ix
    push iy
    push ex1
    push ex2
    push ex3
    push a0
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02
    jmp.ls cmd_sattr_034
    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    ldi.dw ex3, 8
    xor ex1, ex1
    xor ex2, ex2
    xor a0, a0
cmd_sattr_l:
    lod.b xl2, [iy:a0]
    cmp.b xl2, 0x30
    jmp.ls cmd_sattr_034
    cmp.b xl2, 0x31
    jmp.gr cmd_sattr_034
    sub.b xl2, 0x30
    lsl ex1, 1
    or ex1, ex2
    inc a0
    dec ex3
    jmp.nz cmd_sattr_l
    lod.dw a0, [0x0008287C]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_sattr_001
    cmp.b xl7, 2
    jmp.eq cmd_sattr_002
    cmp.b xl7, 14
    jmp.eq cmd_sattr_014
    cmp.b xl7, 35
    jmp.eq cmd_sattr_035
    cmp.b xl7, 36
    jmp.eq cmd_sattr_036
    cmp.b xl7, 52
    jmp.eq cmd_sattr_052
    cmp.b xl7, 53
    jmp.eq cmd_sattr_053
cmd_sattr_end:
    pop a0
    pop ex3
    pop ex2
    pop ex1
    pop iy
    pop ix
    pop fl
    ret
cmd_sattr_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_sattr_end
cmd_sattr_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_sattr_end
cmd_sattr_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_sattr_end
cmd_sattr_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_sattr_end
cmd_sattr_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_sattr_end
cmd_sattr_036:
    ldi.dw ix, invalid_disk
    call print
    jmp cmd_sattr_end
cmd_sattr_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_sattr_end
cmd_sattr_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_sattr_end

cmd_expand:
    push fl
    push iy
    push ix
    push ex1
    push ex2
    push a0
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02
    jmp.ls cmd_expand_034

    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    xor a0, a0
    xor ex1, ex1
    xor ex2, ex2

cmd_expand_asmsize:
    lod.b xl2, [iy:a0]
    cmp.b xl2, 0x00
    jmp.eq cmd_expand_asms_end
    mul.dw ex1, 10
    cmp.b xl2, 0x39
    jmp.gr cmd_expand_034
    sub.b xl2, 0x30
    add ex1, ex2
    inc a0
    jmp cmd_expand_asmsize
cmd_expand_asms_end:
    add.dw ex1, 3
    lsr ex1, 2
    lod.dw a0, [0x00082874]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_expand_001
    cmp.b xl7, 2
    jmp.eq cmd_expand_002
    cmp.b xl7, 3
    jmp.eq cmd_expand_003
    cmp.b xl7, 14
    jmp.eq cmd_expand_014
    cmp.b xl7, 35
    jmp.eq cmd_expand_035
    cmp.b xl7, 36
    jmp.eq cmd_expand_036
    cmp.b xl7, 52
    jmp.eq cmd_expand_052
    cmp.b xl7, 53
    jmp.eq cmd_expand_053
cmd_expand_end:
    pop a0
    pop ex2
    pop ex1
    pop ix
    pop iy
    pop fl
    ret
cmd_expand_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_expand_end
cmd_expand_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_expand_end
cmd_expand_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_expand_end
cmd_expand_003:
    ldi.dw ix, disk_full
    call print
    jmp cmd_expand_end
cmd_expand_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_expand_end
cmd_expand_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_expand_end
cmd_expand_036:
    ldi.dw ix, invalid_disk
    call print
    jmp cmd_expand_end
cmd_expand_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_expand_end
cmd_expand_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_expand_end

cmd_shrink:
    push fl
    push iy
    push ix
    push ex1
    push ex2
    push a0
    xor ex7, ex7
    lod.b xl1, [0x00082640]
    cmp.b xl1, 0x02
    jmp.ls cmd_shrink_034

    lod.dw ix, [0x00082604]
    lod.dw iy, [0x00082608]
    xor a0, a0
    xor ex1, ex1
    xor ex2, ex2

cmd_shrink_asmsize:
    lod.b xl2, [iy:a0]
    cmp.b xl2, 0x00
    jmp.eq cmd_shrink_asms_end
    mul.dw ex1, 10
    cmp.b xl2, 0x39
    jmp.gr cmd_shrink_034
    sub.b xl2, 0x30
    add ex1, ex2
    inc a0
    jmp cmd_shrink_asmsize
cmd_shrink_asms_end:
    lsr ex1, 2
    lod.dw a0, [0x00082878]
    callr a0
    cmp.b xl7, 1
    jmp.eq cmd_shrink_001
    cmp.b xl7, 2
    jmp.eq cmd_shrink_002
    cmp.b xl7, 14
    jmp.eq cmd_shrink_014
    cmp.b xl7, 35
    jmp.eq cmd_shrink_035
    cmp.b xl7, 36
    jmp.eq cmd_shrink_036
    cmp.b xl7, 52
    jmp.eq cmd_shrink_052
    cmp.b xl7, 53
    jmp.eq cmd_shrink_053
cmd_shrink_end:
    pop a0
    pop ex2
    pop ex1
    pop ix
    pop iy
    pop fl
    ret
cmd_shrink_034:
    ldi.b xl7, 34
    ldi.dw ix, invalid_parameter
    call print
    jmp cmd_shrink_end
cmd_shrink_001:
    ldi.dw ix, file_not_found
    call print
    jmp cmd_shrink_end
cmd_shrink_002:
    ldi.dw ix, no_access
    call print
    jmp cmd_shrink_end
cmd_shrink_014:
    ldi.dw ix, dir_not_found
    call print
    jmp cmd_shrink_end
cmd_shrink_035:
    ldi.dw ix, invalid_path_format
    call print
    jmp cmd_shrink_end
cmd_shrink_036:
    ldi.dw ix, invalid_disk
    call print
    jmp cmd_shrink_end
cmd_shrink_052:
    ldi.dw ix, unknown_fs
    call print
    jmp cmd_shrink_end
cmd_shrink_053:
    ldi.dw ix, long_path
    call print
    jmp cmd_shrink_end

cmd_font:
    ldi.dw ix, test
    ldi.dw ex1, 4
    lod.dw a0, [0x00082874]
    callr a0

    ldi.dw ix, test
    ldi.dw ex1, 2
    lod.dw a0, [0x00082878]
    callr a0
    halt

parse_command:
    push fl
    push iy
    push ix
    push a0
    push a1
    push a6
    push a7
    push xl7
    ldi.dw ix, 0x00082300
    ldi.dw iy, 0x00082600
    ldi.dw a1, 15
    xor a7, a7
    xor a6, a6
    xor a0, a0
    str.dw ix, [iy]
    add.dw iy, 4
extract_args_l:
    lod.b xl7, [ix:a7]
    inc a7
    cmp.b xl7, 0x00
    jmp.eq extract_args_end
    cmp.b xl7, 0x20
    jmp.ne extract_args_l
    dec a7
    inc a6
    str.b r0, [ix:a7]
    inc a7
    copy a0, ix
    add a0, a7
    str.dw a0, [iy]
    add.dw iy, 4
    dec a1
    jmp.nz extract_args_l
    inc a7
    str.b r0, [ix:a7]
extract_args_end:
    str.b a6, [0x00082640]
    pop xl7
    pop a7
    pop a6
    pop a1
    pop a0
    pop ix
    pop iy
    pop fl
    ret

wait_key:
    lod.b xl7, [0x0002000B]
    cmp.b xl7, 0x00
    jmp.eq wait_key
    ret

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

print_unary:
    push fl
print_unary_l:
    str.b xl7, [0x00020018]
    dec xl6
    jmp.nz print_unary_l
    pop fl
    ret

    ; ex1 = value
dw2d:
    push fl
	push ex4
    push ex3
    push ex2
    push ex1
    copy ex3, ex1
    xor ex4, ex4
dw2d_l:
	copy ex2, ex3
    div.dw ex3, 10
    rem.dw ex2, 10
    copy ex1, ex2
    add.b xl1, 0x30
    push xl1
    inc ex4
    cmp.dw ex3, 0x00000000
    jmp.nz dw2d_l
dw2d_decout:
    dec ex4
    pop xl1
    str.b xl1, [0x00020018]
    jmp.nz dw2d_decout
    pop ex1
    pop ex2
    pop ex3
    pop ex4
    pop fl
	ret

    ; xl1 = byte
h2a:
    push fl
    push ex1
    push ex2
    push ex3
    ldi.b xl3, 0x0F
    copy xl2, xl1
    and xl1, xl3
    lsr xl2, 4
    ldi.b xl3, 0x09
    cmp xl2, xl3
    jmp.gr h2a_low
    add.b xl2, 0x30
    jmp h2a_low_skip0
h2a_low:
    add.b xl2, 0x37
h2a_low_skip0:
    cmp xl1, xl3
    jmp.gr h2a_high
    add.b xl1, 0x30
    jmp h2a_high_skip0
h2a_high:
    add.b xl1, 0x37
h2a_high_skip0:
    str.b xl2, [0x00020018]
    str.b xl1, [0x00020018]
    pop ex3
    pop ex2
    pop ex1
    pop fl
    ret

.DATA
buffer: .db 0, 0, 0, 0
cmd: .db ":", 0x5C, 0
cmd1: .db " $ ", 0

file_not_found: .db 10, "[001] File not found!", 10, 0

cmdt_cls: .dd cls, cmd_cls
cmdt_help: .dd help, cmd_help
cmdt_3F: .dd C3F, cmd_help
cmdt_uptime: .dd uptime, cmd_uptime
cmdt_type: .dd type, cmd_type
cmdt_echo: .dd echo, cmd_echo
cmdt_ver: .dd ver, cmd_ver
cmdt_mem: .dd mem, cmd_mem
cmdt_date: .dd date, cmd_date
cmdt_d: .dd d, cmd_date
cmdt_time: .dd time, cmd_time
cmdt_t: .dd t, cmd_time
cmdt_dtime: .dd dtime, cmd_dtime
cmdt_dtime_alias: .dd dtime_alias, cmd_dtime
cmdt_run: .dd run, cmd_run
cmdt_make: .dd make, cmd_make
cmdt_mk: .dd mk, cmd_make
cmdt_delete: .dd delete, cmd_delete
cmdt_del: .dd del, cmd_delete
cmdt_xdel: .dd xdel, cmd_xdel
cmdt_cd: .dd cd, cmd_cd
cmdt_dir: .dd dir, cmd_dir
cmdt_mkdir: .dd mkdir, cmd_mkdir
cmdt_md: .dd md, cmd_mkdir
cmdt_rmdir: .dd rmdir, cmd_rmdir
cmdt_rd: .dd rd, cmd_rmdir
cmdt_rename: .dd rename, cmd_rename
cmdt_ren: .dd ren, cmd_rename
cmdt_rdir: .dd rdir, cmd_rdir
cmdt_copy: .dd copycom, cmd_copy
cmdt_xcopy: .dd xcopy, cmd_xcopy
cmdt_mode: .dd mode, cmd_mode
cmdt_m: .dd m, cmd_mode
cmdt_color: .dd color, cmd_color
cmdt_dump: .dd dump, cmd_dump
cmdt_debug: .dd debug, cmd_debug
cmdt_config: .dd config, cmd_config
cmdt_cfg: .dd cfg, cmd_config
cmdt_dskinfo: .dd dskinfo, cmd_dskinfo
cmdt_fsinfo: .dd fsinfo, cmd_fsinfo
cmdt_memmap: .dd memmap, cmd_memmap
cmdt_mmap: .dd mmap, cmd_memmap
cmdt_disk: .dd disk, cmd_disk
cmdt_charmap: .dd charmap, cmd_charmap
cmdt_chmp: .dd chmp, cmd_charmap
cmdt_shutdown: .dd shutdown, cmd_shutdown
cmdt_off: .dd off, cmd_shutdown
cmdt_reboot: .dd reboot, cmd_reboot
cmdt_rmattr: .dd rmattr, cmd_rmattr
cmdt_rmat: .dd rmat, cmd_rmattr
cmdt_sattr: .dd sattr, cmd_sattr
cmdt_sat: .dd sat, cmd_sattr
cmdt_expand: .dd expand, cmd_expand
cmdt_xpan: .dd xpan, cmd_expand
cmdt_shrink: .dd shrink, cmd_shrink
cmdt_shr: .dd shr, cmd_shrink
cmdt_font: .dd font, cmd_font

cls: .db "CLS", 0
help: .db "HELP", 0
C3F: .db "?", 0
uptime: .db "UPTIME", 0
type: .db "TYPE", 0
echo: .db "ECHO", 0
ver: .db "VER", 0
mem: .db "MEM", 0
date: .db "DATE", 0
d: .db "D", 0
time: .db "TIME", 0
t: .db "T", 0
dtime: .db "DTIME", 0
dtime_alias: .db "DT", 0
run: .db "RUN", 0
make: .db "MAKE", 0
mk: .db "MK", 0
delete: .db "DELETE", 0
del: .db "DEL", 0
xdel: .db "XDEL", 0
cd: .db "CD", 0
dir: .db "DIR", 0
mkdir: .db "MKDIR", 0
md: .db "MD", 0
rmdir: .db "RMDIR", 0
rd: .db "RD", 0
rename: .db "RENAME", 0
ren: .db "REN", 0
rdir: .db "RDIR", 0
copycom: .db "COPY", 0
xcopy: .db "XCOPY", 0
mode: .db "MODE", 0
m: .db "M", 0
color: .db "COLOR", 0
dump: .db "DUMP", 0
debug: .db "RDUMP", 0
config: .db "CONFIG", 0
cfg: .db "CFG", 0
dskinfo: .db "DSKINFO", 0
fsinfo: .db "FSINFO", 0
memmap: .db "MEMMAP", 0
mmap: .db "MMAP", 0
disk: .db "DISK", 0
charmap: .db "CHARMAP", 0
chmp: .db "CHMP", 0
shutdown: .db "SHUTDOWN", 0
off: .db "OFF", 0
reboot: .db "REBOOT", 0
rmattr: .db "RMATTR", 0
rmat: .db "RMAT", 0
sattr: .db "SATTR", 0
sat: .db "SAT", 0
expand: .db "EXPAND", 0
xpan: .db "XPAN", 0
shrink: .db "SHRINK", 0
shr: .db "SHR", 0
font: .db "FONT", 0

no_access: .db 10, "[002] Access denied!", 10, 0
disk_full: .db 10, "[003] The disk is full!", 10, 0
disk_timeout: .db 10, "[006] Disk timed out!", 10, 0
bad_sector: .db 10, "[007] Bad sector!", 10, 0
file_exist: .db 10, "[009] This file already exist!", 10, 0
dir_full: .db 10, "[010] Directory is full!", 10, 0
long_name: .db 10, "[011] File name is too long!", 0
long_ext: .db 10, "[012] File extension is too long!", 0
dir_not_found: .db 10, "[014] Directory not found!", 10, 0
dir_contains_files: .db 10, "[015] This directory contains files!", 10, 0
chain_damaged: .db 10, "[016] This file or directory is corrupted!", 0
file_corrupted: .db 10, "[041] The file is corrupted!", 0
unknown_exception: .db 10, "[032] Unknown error!", 0
out_of_memory: .db 10, "[033] Out of memory!", 10, 0
invalid_parameter: .db 10, "[034] Invalid parameter!", 10, 0
invalid_path_format: .db 10, "[035] Invalid path format!", 10, 0
invalid_drive: .db 10, "[036] Invalid drive!", 10, 0
invalid_name: .db 10, "[037] Invalid name!", 10, 0
read_only: .db 10, "[039] File is read-only!", 10, 0
invalid_file_format: .db 10, "[042] Invalid file format!", 10, 0
disk_not_ready: .db 10, "[044] Disk not ready!", 0
device_error: .db 10, "[045] Device error!", 0
kbd_error: .db 10, "[046] Keyboard error!", 0
display_error: .db 10, "[047] Display error!", 0
internal_error: .db 10, "[048] Internal error!", 0
unknown_cmd: .db 10, "[049] Unknown command!", 10, 0
wrong_mode: .db 10, "[050] Wrong mode!", 10, 0
unknown_fs: .db 10, "[052] Unknown file system!", 10, 0
long_path: .db 10, "[053] Path to long!", 10, 0
non_executable: .db 10, "[054] Not executable file!", 10, 0

mem_all: .db 10, "All .......... ", 0
mem_sys: .db 10, "System ....... ", 0
mem_dos: .db 10, "Alloc  ....... ", 0
mem_free: .db 10, "Free ......... ", 0

config_memmap: .db 10, " Memory map", 10, 0
config_bios: .db 10, "0x00000000-0x0000FFFF = BIOS"
config_cmos: .db 10, "0x00010000-0x0001E7FF = Settings & CMOS"
config_chmp: .db 10, "0x0001E800-0x0001FFFF = Character map"
config_mmio: .db 10, "0x00020000-0x0002FFFF = Mem-mapped I/O"
config_ddct: .db 10, "0x00030000-0x0003FFFF = DDCT"
config_bram: .db 10, "0x00040000-0x0004FFFF = BIOS memory"
config_vram: .db 10, "0x00050000-0x0005FFFF = VRAM window"
config_dwfs: .db 10, "0x00060000-0x00081FFF = File system"
config_gsvt: .db 10, "0x00082000-0x000827FF = DOS Block"
config_krnl: .db 10, "0x00082800-0x000927FF = Kernel"
config_shll: .db 10, "0x00092800-0x000A27FF = Shell"
config_lenp: .db 10, "0x000A4000 = Legacy entry point"
config_hmep: .db 10, "0x00100000 = High entry point", 10, 0

dskinfo_listing: .db 10, " Disk listing", 10, 0
dskinfo_header: .db 10, "#Disk  #Capacity   #FS     #F", 10, 0
dskinfo_bootable: .db "Bt", 0
dskinfo_dwfs1: .db "DWFS1", 0
dskinfo_unkfs: .db "Unknown", 0
dskinfo_nonfs: .db "None", 0

fsinfo_listing: .db 10, " DWFS listing", 10, 0
fsinfo_header: .db 10, "#Disk  #Capacity   #Free       #Entries", 10, 0

dir_header: .db 10, "#Name     #Ext        #Size        #Attr", 10, 0
cmd_dir_dirmark: .db " <DIR>", 0

help_msg: .db 10, " Commands list", 10, 0
help_hdb: .db 10, "Name/Alias <Args>               Description", 10, 0
help_cls: .db 10, "cls                            Clean screen"
help_help: .db 10, "help/?                         Get command list"
help_type: .db 10, "type <path>                    Display file content"
help_echo: .db 10, "echo <text>                    Print string"
help_ver: .db 10, "ver                            Check 48-DOS version"
help_mem: .db 10, "mem                            View memory data"
help_date: .db 10, "date/d                         Get current date (dd.mm.yyyy)"
help_time: .db 10, "time/t                         Get current time (hh:mm:ss)"
help_dtime: .db 10, "dtime/dt                       Get current date and time"
help_run: .db 10, "run <path> <args>              Run program"
help_make: .db 10, "make/mk <path>                 Create file"
help_delete: .db 10, "delete/del <path>              Delete file"
help_xdel: .db 10, "xdel <path>                    Extended delete (Coming in 48-DOS 2.0)"
help_cd: .db 10, "cd <path>                      Go to directory"
help_dir: .db 10, "dir                            View directory files"
help_mkdir: .db 10, "mkdir/md <path>                Create directory", 0
help_press: .db 10, "Press any key to continue . . .", 10, 0
help_rmdir: .db 10, "rmdir/rd <path>                Delete directory"
help_rename: .db 10, "rename/ren <path> <new-name>   Rename file"
help_rdir: .db 10, "rdir <path> <new-name>         Rename directory"
help_copy: .db 10, "copy <path-src> <path-dest>    Copy file"
help_xcopy: .db 10, "xcopy <path-src> <path-dest>   Extended copy (Coming in 48-DOS 2.0)"
help_mode: .db 10, "mode/m <imm8>                  Change text mode"
help_color: .db 10, "color <bg/fg>                  Change terminal color (4 bit, 16 colors)"
help_dump: .db 10, "dump <base> <count>            View memory content"
help_debug: .db 10, "rdump                          Get registers dump"
help_config: .db 10, "config/cfg                     Get system config"
help_dskinfo: .db 10, "dskinfo                        View disk info"
help_fsinfo: .db 10,  "fsinfo                         File system info"
help_memmap: .db 10, "memmap/mmap                    View memory map"
help_disk: .db 10, "disk <letter>                  Change disk"
help_chmp: .db 10, "charmap/chmp                   View character map", 0
help_press1: .db 10, "Press any key to continue . . .", 10, 0
help_shutdown: .db 10, "shutdown/off                   Shut down the system"
help_reboot: .db 10, "reboot                         Restart computer", 
help_rmattr: .db 10, "rmattr/rmat <bin>              Remove attributes"
help_sattr: .db 10,  "sattr/sat <bin>                Set attributes"
help_expand: .db 10, "expand/xpan <path> <size>      Expand file"
help_shrink: .db 10, "shrink/shr <path> <size>       Shrink file", 10, 0

ver_msg: .db 10, "48-DOS Version 1.00", 10, "Build for PC48 (i48)", 10, "Made by FLUSIKS", 10, 10, "Developers:", 10, "- FLUSIKS (https://github.com/FLUSIKS)", 10, "- TheCawa (https://github.com/TheCawa)", 10, 0
shutdown_msg: .db 10, "Now you can turn off the computer.", 0

config_header: .db 10, " Computer configuration", 10, 0
config_dosver: .db "DOS: v1.0.0", 10
config_biosver: .db "BIOS: ", 0
config_curdisk: .db "Current disk: ", 0

dump_hex: .db 10, "  0  1  2  3  4  5  6  7  8  9  A  B  C  D  E  F     ASCII", 10, 0