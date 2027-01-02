; ===========================
; CBIOS v0.4.2 - Cawa's BIOS
; ===========================

.org 0x000000
.text

preinit:
    CLI
    JMP init
    NOP

biosman: .dd 0x000CB105
biosver: .dd 0x00040002
biosstr: .db "CBIOS v0.4.2", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
rdsec:   .dd read_disk
wrsec:   .dd write_disk

init:
    LDI.DW IX, 0x00020019
    LDI.B XL1, 0x05
    STR.B XL1, [IX]
    LDI.B XL1, 0x03
    STR.B XL1, [IX]
    LDI.B XL1, 0x07
    STR.B XL1, [IX+2]
    LOD.B XL1, [0x00010C24]
    STR.B XL1, [IX+1]
    LOD.B XL2, [0x0002001D]
    LDI.B XL3, 0x01
    AND XL2, XL3
    CMP.B XL2, 0x00
    JMP.E vmode_done
    STR.B R0, [IX+1]
vmode_done:
    LDI.B XL1, 0x01
    STR.B XL1, [IX]
    LDI.DW SP, 0x0004FF00
    LDI.DW BP, 0x00047F80
    STR.DW R0, [logo_active]
    STR.DW R0, [cmos_was_bad]

idtr_init:
    LDI.DW IDTR, 0x00010000
    LDI.DW A0, 0x13
    LSL A0, 2
    LDI.DW EX1, disk_isr
    STR.DW EX1, [IDTR:A0]
    LDI.DW IY, read_disk
    STR.DW IY, [0x00030104]
    LDI.DW IY, write_disk
    STR.DW IY, [0x00030108]
    LDI.DW IY, disk_isr
    STR.DW IY, [0x0004FC04]
    CALL cmos_load

    CALL main
    HALT

main:
    LDI.DW EX1, 0
    LDI.DW EX2, 0
    LDI.DW IX, msg_init
    CALL print_at

    LDI.DW EX1, 0
    LDI.DW EX2, 2
    LDI.DW IX, msg_ram
    CALL print_at
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    CALL memtest
    LDI.DW IX, msg_kb
    CALL print_string_nt

    LOD.DW EX1, [cmos_was_bad]
    CMP EX1, R0
    JMP.E main_cmos_ok
    LDI.DW EX1, 0
    LDI.DW EX2, 4
    LDI.DW IX, msg_cmos_err
    CALL print_at
    LDI.DW IX, beep_err_cmos
    CALL psg_play
main_cmos_ok:

    CALL logo_install
    CALL build_dlt
    CALL draw_device_table
    LDI.DW IX, beep_post_ok
    CALL psg_play

    LDI.DW EX1, 0
    LDI.DW EX2, 16
    LDI.DW IX, msg_press_del
    CALL print_at

    CALL wait_for_boot_key
    LDI.DW EX6, 1
    CMP EX1, EX6
    JMP.E setup_enter
    LDI.DW EX6, 2
    CMP EX1, EX6
    JMP.E call_boot_menu

    CALL find_boot_drive
    JMP do_boot_load

call_boot_menu:
    CALL boot_menu
    CMP EX1, R0
    JMP.NE do_boot_load
    CALL find_boot_drive

do_boot_load:
    LDI.DW EX1, 0
    LDI.DW EX2, 21
    LDI.DW IX, msg_loading
    CALL print_at
    XOR EX1, EX1
    XOR EX2, EX2
    XOR EX3, EX3
    XOR EX4, EX4
    XOR EX5, EX5
    XOR EX6, EX6
    XOR EX7, EX7
    LDI.DW IX, 0x00060000
    LDI.DW EX3, 0x00000001
    LOD.DW A1, [0x00030104]
    CALLR A1
    LOD.DW EX1, [disk_status]
    CMP EX1, R0
    JMP.E boot_read_ok
    LDI.DW EX6, 0xFFFFFFFF
    CMP EX1, EX6
    JMP.E disk_timeout_error
    LDI.DW EX6, 0xFFFFFFFD
    CMP EX1, EX6
    JMP.E disk_nomedia_error
    JMP disk_read_error

boot_read_ok:
    LDI.DW EX7, 2000
    STR.DW EX7, [0x00020031]
cbios_delay:
    LOD.DW EX7, [0x00020031]
    CMP.DW EX7, 1000
    JMP.GR cbios_delay

    CALL logo_restore
    CALL psg_silence
    LDI.B XL1, 0x05
    STR.B XL1, [0x00020019]
    LDI.B XL1, 0x03
    STR.B XL1, [0x00020019]
    STR.B R0, [0x0002001A]
    LDI.B XL1, 0x07
    STR.B XL1, [0x0002001B]
    LDI.B XL1, 0x01
    STR.B XL1, [0x00020019]
    LOD.DW EX1, [0x00010C20]
    COPY EX2, EX1
    LDI.DW EX3, 0x00000030
    AND EX2, EX3
    CMP EX2, EX3
    JMP.NE boot_entry_std
    LDI.DW EX2, 0x00000040
    AND EX1, EX2
    CMP EX1, R0
    JMP.E boot_entry_std
    JMA 0x00060000
boot_entry_std:
    JMA 0x00060008

disk_read_error:
    LDI.B XL1, 0x0A
    STR.B XL1, [0x00020018]
    LDI.DW IX, msg_disk_error
    CALL print_string_nt
    LDI.DW IX, beep_err_read
    CALL psg_play
    CALL logo_restore
    HALT

disk_timeout_error:
    LDI.B XL1, 0x0A
    STR.B XL1, [0x00020018]
    LDI.DW IX, msg_timeout
    CALL print_string_nt
    LDI.DW IX, beep_err_timeout
    CALL psg_play
    CALL logo_restore
    HALT

disk_not_found_error:
    LDI.B XL1, 0x0A
    STR.B XL1, [0x00020018]
    LDI.DW IX, msg_no_disk
    CALL print_string_nt
    LDI.DW IX, beep_err_noboot
    CALL psg_play
    CALL logo_restore
    HALT

disk_nomedia_error:
    LDI.B XL1, 0x0A
    STR.B XL1, [0x00020018]
    LDI.DW IX, msg_no_media
    CALL print_string_nt
    LDI.DW IX, beep_err_noboot
    CALL psg_play
    CALL logo_restore
    HALT

check_bootable:
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH A0
    PUSH A1
    PUSH A7
    LOD.DW EX2, [0x00010C20]
    LDI.DW EX3, 0x00000030
    AND EX2, EX3
    CMP EX2, EX3
    JMP.E cb_yes
    LDI.DW IX, 0x00060000
    XOR EX2, EX2
    LDI.DW EX3, 0x00000001
    LOD.DW A1, [0x00030104]
    CALLR A1
    LOD.DW EX6, [disk_status]
    CMP EX6, R0
    JMP.NE cb_no
    LOD.DW EX1, [0x00060000]
    LDI.DW EX2, 0xB007AB1E
    CMP EX1, EX2
    JMP.NE cb_no
cb_yes:
    LDI.DW EX1, 1
    JMP cb_done
cb_no:
    XOR EX1, EX1
cb_done:
    POP A7
    POP A1
    POP A0
    POP IX
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    RET

; EX7 = drive. EX1 = 1 bootable, 0 not. EX5/EX6/EX7 preserved.
fbd_test:
    PUSH EX2
    PUSH EX5
    STR.DW EX7, [0x00020116]
    LOD.DW EX2, [0x00020100]
    LDI.DW EX5, 0x000000FF
    AND EX2, EX5
    CMP.B XL2, 0x01
    JMP.NE fbt_no
    LOD.DW EX2, [0x00020110]
    CMP.B XL2, 0x00
    JMP.NE fbt_no
    POP EX5
    POP EX2
    CALL check_bootable
    RET
fbt_no:
    XOR EX1, EX1
    POP EX5
    POP EX2
    RET

find_boot_drive:
    PUSH EX5
    PUSH EX6
    PUSH EX7
    LOD.DW EX7, [boot_default_drive]
    CMP.B XL7, 0xFF
    JMP.E fbd_scan
    LDI.DW EX6, 4
    CMP EX7, EX6
    JMP.GE fbd_scan
    CALL fbd_test
    CMP EX1, R0
    JMP.NE fbd_found
fbd_scan:
    LDI.DW EX6, 4
    XOR EX7, EX7
fbd_loop:
    CALL fbd_test
    CMP EX1, R0
    JMP.NE fbd_found
    INC EX7
    DEC EX6
    JMP.NZ fbd_loop
    POP EX7
    POP EX6
    POP EX5
    JMP disk_not_found_error
fbd_found:
    POP EX7
    POP EX6
    POP EX5
    RET

memtest:
    LOD.DW EX1, [0x0002000C]
    LSR EX1, 10
    CALL print_udw
    RET

read_disk:
    PUSH FL
    PUSH EX1
    PUSH A0
    PUSH A1
    PUSH A7
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    LOD.DW EX7, [0x00020100]
    LDI.B XL5, 1
    AND EX7, EX5
    CMP.B XL7, 0x01
    JMP.NE read_disk_nomedia
    XOR A0, A0
    XOR A7, A7
read_disk_loop_sectors:
    XOR A7, A7
    LDI.DW EX4, 256
    STR.DW EX2, [0x00020112]
    LDI.B XL7, 2
    STR.B XL7, [0x00020111]
    LDI.DW EX6, 0x0000FFFF
read_disk_wait_ready:
    LOD.DW EX7, [0x00020110]
    LDI.B XL5, 1
    AND EX7, EX5
    CMP EX7, R0
    JMP.E read_disk_check_err
    DEC EX6
    CMP.DW EX6, 0x00000000
    JMP.NE read_disk_wait_ready
    LDI.DW EX1, 0xFFFFFFFF
    STR.DW EX1, [disk_status]
    JMP read_disk_done
read_disk_check_err:
    LOD.DW EX7, [0x00020110]
    LDI.B XL5, 2
    AND EX7, EX5
    CMP EX7, R0
    JMP.NE read_disk_ioerr
    LDI.B XL7, 1
    STR.B XL7, [0x00020111]
    XOR EX7, EX7
    STR.B XL7, [0x00020111]
read_disk_read_data:
    STR.DW A7, [0x0002011C]
    LOD.DW EX1, [0x0002011A]
    STR.DW EX1, [IX:A0]
    ADD.DW A7, 4
    ADD.DW A0, 4
    DEC EX4
    JMP.NZ read_disk_read_data
    ADD IX, A0
    XOR A0, A0
    INC EX2
    DEC EX3
    JMP.NZ read_disk_loop_sectors
    STR.DW R0, [disk_status]
    STR.DW R0, [0x0002011C]
    JMP read_disk_done
read_disk_ioerr:
    LDI.B XL7, 1
    STR.B XL7, [0x00020111]
    XOR EX7, EX7
    STR.B XL7, [0x00020111]
    LDI.DW EX1, 0xFFFFFFFE
    STR.DW EX1, [disk_status]
    JMP read_disk_done
read_disk_nomedia:
    LDI.DW EX1, 0xFFFFFFFD
    STR.DW EX1, [disk_status]
read_disk_done:
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP A7
    POP A1
    POP A0
    POP EX1
    POP FL
    RET

write_disk:
    PUSH FL
    PUSH EX1
    PUSH A0
    PUSH A1
    PUSH A7
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    LOD.DW EX7, [0x00020100]
    LDI.B XL5, 1
    AND EX7, EX5
    CMP.B XL7, 0x01
    JMP.NE write_disk_nomedia
    XOR A0, A0
write_disk_loop_sectors:
    XOR A7, A7
    LDI.DW EX4, 256
    STR.DW EX2, [0x00020112]
write_disk_write_data:
    STR.DW A7, [0x0002011C]
    LOD.DW EX1, [IX:A0]
    LDI.B XL7, 8
    STR.DW EX1, [0x0002011B]
    STR.DW EX7, [0x00020111]
    XOR EX7, EX7
    STR.DW EX7, [0x00020111]
    ADD.DW A7, 4
    ADD.DW A0, 4
    DEC EX4
    JMP.NZ write_disk_write_data
    LDI.B XL7, 4
    STR.DW EX7, [0x00020111]
    LDI.DW EX6, 0x0000FFFF
write_disk_wait_ready:
    LOD.DW EX7, [0x00020110]
    LDI.B XL5, 1
    AND EX7, EX5
    CMP EX7, R0
    JMP.E write_disk_check_err
    DEC EX6
    CMP.DW EX6, 0x00000000
    JMP.NE write_disk_wait_ready
    LDI.DW EX1, 0xFFFFFFFF
    STR.DW EX1, [disk_status]
    JMP write_disk_done
write_disk_check_err:
    LOD.DW EX7, [0x00020110]
    LDI.B XL5, 2
    AND EX7, EX5
    CMP EX7, R0
    JMP.NE write_disk_ioerr
    LDI.B XL7, 1
    STR.B XL7, [0x00020111]
    XOR EX7, EX7
    STR.B XL7, [0x00020111]
    ADD IX, A0
    XOR A0, A0
    INC EX2
    DEC EX3
    JMP.NZ write_disk_loop_sectors
    STR.DW R0, [disk_status]
    STR.DW R0, [0x0002011C]
    JMP write_disk_done
write_disk_ioerr:
    LDI.B XL7, 1
    STR.B XL7, [0x00020111]
    XOR EX7, EX7
    STR.B XL7, [0x00020111]
    LDI.DW EX1, 0xFFFFFFFE
    STR.DW EX1, [disk_status]
    JMP write_disk_done
write_disk_nomedia:
    LDI.DW EX1, 0xFFFFFFFD
    STR.DW EX1, [disk_status]
write_disk_done:
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP A7
    POP A1
    POP A0
    POP EX1
    POP FL
    RET

disk_isr:
    CLI
    PUSH FL
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH A0
    PUSH A1
    PUSH A2
    PUSH A7
    PUSH IX
    PUSH IY
    CMP EX1, R0
    JMP.E disk_isr_end
    CMP.B EX1, 0x01
    JMP.E disk_isr_rd
    CMP.B EX1, 0x02
    JMP.E disk_isr_wr
    JMP disk_isr_end
disk_isr_rd:
    CALL read_disk
    JMP disk_isr_end
disk_isr_wr:
    CALL write_disk
disk_isr_end:
    POP IY
    POP IX
    POP A7
    POP A2
    POP A1
    POP A0
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP FL
    IRET

copy_block:                     ; IX src, IY dst, A0 count
    PUSH EX1
    PUSH A1
    XOR A1, A1
copy_block_l:
    LOD.B XL1, [IX:A1]
    STR.B XL1, [IY:A1]
    INC A1
    DEC A0
    JMP.NZ copy_block_l
    POP A1
    POP EX1
    RET

; -----------------------------------------------------------------------------
; CMOS: 48 bytes = password 32 + params 4 + video 4 + bootdrv 4 + checksum 4
; checksum = 0 - sum(first 11 dwords)
; params bits: 0=password req, 1=logo OFF, 2=beep OFF, 4-5=bypass signature, 6=legacy boot entry
; -----------------------------------------------------------------------------
cmos_sum44:                     ; EX1 = sum of 11 dwords at cmos_temp
    PUSH IX
    PUSH EX2
    PUSH EX3
    PUSH A1
    LDI.DW IX, cmos_temp
    XOR A1, A1
    XOR EX1, EX1
    LDI.DW EX2, 11
cs_l:
    LOD.DW EX3, [IX:A1]
    ADD EX1, EX3
    ADD.DW A1, 4
    DEC EX2
    JMP.NZ cs_l
    POP A1
    POP EX3
    POP EX2
    POP IX
    RET

cmos_fixsum:                    ; recompute checksum field in temp
    PUSH EX1
    CALL cmos_sum44
    NOT EX1
    INC EX1
    STR.DW EX1, [cmos_sum]
    POP EX1
    RET

cmos_defaults:                  ; load sane defaults into temp
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A1
    LDI.DW IX, cmos_temp
    XOR A1, A1
    LDI.DW A0, 32
cd_zero:
    STR.B R0, [IX:A1]
    INC A1
    DEC A0
    JMP.NZ cd_zero
    STR.DW R0, [cmos_params]
    STR.DW R0, [cmos_video]
    LDI.DW A0, 0xFFFFFFFF
    STR.DW A0, [cmos_bootdrv]
    POP A1
    POP A0
    POP IY
    POP IX
    RET

cmos_load:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH IX
    PUSH IY
    PUSH A0
    LDI.DW IX, 0x00010C00
    LDI.DW IY, cmos_temp
    LDI.DW A0, 48
    CALL copy_block
    ; validate checksum
    CALL cmos_sum44
    LOD.DW EX2, [cmos_sum]
    ADD EX1, EX2
    CMP EX1, R0
    JMP.E cl_sum_ok
    CALL cmos_defaults
    CALL cmos_fixsum
    LDI.DW IX, cmos_temp
    LDI.DW IY, 0x00010C00
    LDI.DW A0, 48
    CALL copy_block
    LDI.DW EX1, 1
    STR.DW EX1, [cmos_was_bad]
cl_sum_ok:
    ; sanitize video
    XOR EX1, EX1
    LOD.B XL1, [cmos_video]
    CMP.B XL1, 0x24
    JMP.LS cl_video_ok
    STR.DW R0, [cmos_video]
cl_video_ok:
    LOD.DW EX1, [cmos_bootdrv]
    LDI.DW EX2, 4
    CMP EX1, EX2
    JMP.LS cl_drv_ok
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E cl_drv_ok
    LDI.DW EX1, 0xFFFFFFFF
cl_drv_ok:
    STR.DW EX1, [boot_default_drive]
    LOD.DW EX1, [cmos_params]
    COPY EX2, EX1
    LDI.DW EX3, 0x00000004
    AND EX2, EX3
    LDI.DW EX3, 1
    CMP EX2, R0
    JMP.E cl_beep_on
    XOR EX3, EX3
cl_beep_on:
    STR.DW EX3, [psg_enabled]
    COPY EX2, EX1
    LDI.DW EX3, 0x00000002
    AND EX2, EX3
    LDI.DW EX3, 1
    CMP EX2, R0
    JMP.E cl_logo_on
    XOR EX3, EX3
cl_logo_on:
    STR.DW EX3, [logo_enabled]
    POP A0
    POP IY
    POP IX
    POP EX3
    POP EX2
    POP EX1
    RET

cmos_save:
    PUSH IX
    PUSH IY
    PUSH A0
    CALL cmos_fixsum
    LDI.DW IX, cmos_temp
    LDI.DW IY, 0x00010C00
    LDI.DW A0, 48
    CALL copy_block
    POP A0
    POP IY
    POP IX
    RET

build_dlt:
    PUSH EX1
    PUSH EX2
    PUSH EX6
    PUSH IX
    PUSH IY
    PUSH A7
    LDI.DW IX, 0x00020000
    LDI.DW IY, 0x00010400
    LDI.DW A7, 1
    LDI.DW EX6, 4
bdlt_loop:
    COPY EX1, A7
    LSL EX1, 8
    LOD.DW EX2, [IX+EX1]
    COPY EX1, A7
    LSL EX1, 2
    STR.DW EX2, [IY+EX1]
    INC A7
    DEC EX6
    JMP.NZ bdlt_loop
    POP A7
    POP IY
    POP IX
    POP EX6
    POP EX2
    POP EX1
    RET

; -----------------------------------------------------------------------------
; Logo system (mode 00h only: 80x25, 8x16, 16 colors).
; -----------------------------------------------------------------------------
logo_install:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A2
    XOR EX1, EX1
    LOD.B XL1, [0x0002001A]
    CMP.B XL1, 0x00
    JMP.E li_mode_ok
    CMP.B XL1, 0x12
    JMP.E li_mode_ok
    CMP.B XL1, 0x13
    JMP.E li_mode_ok
    JMP logo_install_done
li_mode_ok:
    LOD.DW EX1, [0x00020060]
    LDI.DW EX2, 80
    CMP EX1, EX2
    JMP.LS logo_install_done
    LOD.DW EX1, [logo_enabled]
    CMP EX1, R0
    JMP.E logo_install_done
    LDI.DW EX6, 50
li_wait:
    LOD.DW EX1, [0x0001FDB0]
    CMP EX1, R0
    JMP.NE li_mapready
    LDI.DW A2, 10
    CALL psg_wait
    DEC EX6
    JMP.NZ li_wait
    JMP logo_install_done
li_mapready:
    LDI.DW IX, logo_code_table
    LDI.DW IY, logo_glyph_data
    LDI.DW A0, logo_backup
    XOR EX4, EX4
    LOD.B XL4, [LOGO_NGLYPH]
    CMP.B XL4, 0
    JMP.E li_patched
li_glyph:
    XOR EX1, EX1
    LOD.B XL1, [IX]
    LDI.DW EX2, 16
    MUL EX2, EX1
    ADD.DW EX2, 0x0001F000
    LDI.DW EX5, 16
li_save:
    LOD.B XL1, [EX2]
    STR.B XL1, [A0]
    INC EX2
    INC A0
    DEC EX5
    JMP.NZ li_save
    SUB.DW EX2, 16
    LDI.DW EX5, 16
li_put:
    LOD.B XL1, [IY]
    STR.B XL1, [EX2]
    INC IY
    INC EX2
    DEC EX5
    JMP.NZ li_put
    INC IX
    DEC XL4
    JMP.NZ li_glyph
li_patched:
    CALL logo_draw
logo_install_done:
    POP A2
    POP A0
    POP IY
    POP IX
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

logo_draw:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A1
    XOR EX1, EX1
    XOR EX2, EX2
    LOD.B XL1, [LOGO_TW]
    LOD.B XL2, [LOGO_TH]
    CMP.B XL1, 0
    JMP.E ld_done
    CMP.B XL2, 0
    JMP.E ld_done
    LOD.DW EX3, [0x00020060]
    COPY EX4, EX3
    SUB EX4, EX1
    DEC EX4
    DEC EX4
    LDI.DW EX5, 1
    COPY EX6, EX5
    MUL EX6, EX3
    ADD EX6, EX4
    LSL EX6, 1
    LDI.DW IX, 0x00050000
    ADD IX, EX6
    LDI.DW IY, logo_cell_table
    COPY EX7, EX3
    SUB EX7, EX1
    LSL EX7, 1
    STR.DW IX, [logo_vram]
    STR.DW EX7, [logo_stride]
    LDI.DW A1, 1
    STR.DW A1, [logo_active]
    COPY A0, EX2
ld_row:
    COPY EX6, EX1
ld_col:
    LOD.W A1, [IY]
    STR.W A1, [IX]
    INC IY
    INC IY
    INC IX
    INC IX
    DEC EX6
    JMP.NZ ld_col
    ADD IX, EX7
    DEC A0
    JMP.NZ ld_row
ld_done:
    POP A1
    POP A0
    POP IY
    POP IX
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

logo_restore:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A1
    LOD.DW A1, [logo_active]
    CMP A1, R0
    JMP.E lr_done
    LDI.DW IX, logo_code_table
    LDI.DW IY, logo_backup
    XOR EX4, EX4
    LOD.B XL4, [LOGO_NGLYPH]
    CMP.B XL4, 0
    JMP.E lr_cells
lr_glyph:
    XOR EX1, EX1
    LOD.B XL1, [IX]
    LDI.DW EX2, 16
    MUL EX2, EX1
    ADD.DW EX2, 0x0001F000
    LDI.DW EX5, 16
lr_put:
    LOD.B XL1, [IY]
    STR.B XL1, [EX2]
    INC IY
    INC EX2
    DEC EX5
    JMP.NZ lr_put
    INC IX
    DEC XL4
    JMP.NZ lr_glyph
lr_cells:
    XOR EX1, EX1
    XOR EX2, EX2
    LOD.B XL1, [LOGO_TW]
    LOD.B XL2, [LOGO_TH]
    LOD.DW IX, [logo_vram]
    LOD.DW EX6, [logo_stride]
    LDI.DW A1, 0x2007
    COPY A0, EX2
lr_row:
    COPY EX2, EX1
lr_col:
    STR.W A1, [IX]
    INC IX
    INC IX
    DEC EX2
    JMP.NZ lr_col
    ADD IX, EX6
    DEC A0
    JMP.NZ lr_row
    STR.DW R0, [logo_active]
lr_done:
    POP A1
    POP A0
    POP IY
    POP IX
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

; -----------------------------------------------------------------------------
; PSG beeper (A0-A7 only, no EX aliasing).
; -----------------------------------------------------------------------------
psg_silence:
    PUSH A0
    XOR A0, A0
    STR.B A0, [0x000200B7]
    STR.B A0, [0x000200B8]
    STR.B A0, [0x000200B9]
    STR.B A0, [0x000200BA]
    POP A0
    RET

psg_wait:                       ; A2 = ms
    PUSH A2
    PUSH A3
    CMP A2, R0
    JMP.E pw_done
    COPY A3, A2
    LSL A2, 1
    STR.DW A2, [0x00020031]
pw_poll:
    LOD.DW A2, [0x00020031]
    CMP A2, A3
    JMP.GR pw_poll
pw_done:
    POP A3
    POP A2
    RET

psg_beep:                       ; A1 = period, A2 = ms
    PUSH A0
    STR.W A1, [0x000200B0]
    LDI.DW A0, 10
    STR.B A0, [0x000200B8]
    LDI.DW A0, 1
    STR.B A0, [0x000200B7]
    CALL psg_wait
    CALL psg_silence
    POP A0
    RET

psg_play:                       ; IX = (period,on,off) triplets, period=0 ends
    PUSH IX
    PUSH A1
    PUSH A2
    PUSH A3
    LOD.DW A1, [psg_enabled]
    CMP A1, R0
    JMP.E pp_done
pp_next:
    LOD.W A1, [IX]
    CMP A1, R0
    JMP.E pp_done
    INC IX
    INC IX
    LOD.W A2, [IX]
    INC IX
    INC IX
    LOD.W A3, [IX]
    INC IX
    INC IX
    CALL psg_beep
    CMP A3, R0
    JMP.E pp_next
    COPY A2, A3
    CALL psg_wait
    JMP pp_next
pp_done:
    CALL psg_silence
    POP A3
    POP A2
    POP A1
    POP IX
    RET

; -----------------------------------------------------------------------------
; Password helpers
; -----------------------------------------------------------------------------
pw_is_set:                      ; EX1 = 1 if password set (temp)
    PUSH IX
    LDI.DW IX, cmos_temp
    LOD.B XL1, [IX]
    CMP.B XL1, 0
    JMP.E pwis_no
    LDI.DW EX1, 1
    JMP pwis_end
pwis_no:
    XOR EX1, EX1
pwis_end:
    POP IX
    RET

pw_input:                       ; IX = 32-byte buffer. EX1 = len, -1 on Esc
    PUSH IX
    PUSH EX7
    PUSH A1
    PUSH A2
    XOR A1, A1
    LDI.DW A2, 32
pwi_clr:
    STR.B R0, [IX:A1]
    INC A1
    DEC A2
    JMP.NZ pwi_clr
    XOR A1, A1
pwi_loop:
    CALL wait_key
    CMP.B XL7, 0x0D
    JMP.E pwi_done
    CMP.B XL7, 0x1B
    JMP.E pwi_cancel
    CMP.B XL7, 0x08
    JMP.E pwi_bs
    CMP.B XL7, 0x7F
    JMP.E pwi_bs
    CMP.B XL7, 0x20
    JMP.LS pwi_loop
    CMP.B XL7, 0x7E
    JMP.GR pwi_loop
    LDI.DW A2, 32
    CMP A1, A2
    JMP.GE pwi_loop
    STR.B XL7, [IX:A1]
    INC A1
    LDI.B XL1, '*'
    STR.B XL1, [0x00020018]
    JMP pwi_loop
pwi_bs:
    CMP A1, R0
    JMP.E pwi_loop
    DEC A1
    STR.B R0, [IX:A1]
    LDI.B XL1, 0x08
    STR.B XL1, [0x00020018]
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    LDI.B XL1, 0x08
    STR.B XL1, [0x00020018]
    JMP pwi_loop
pwi_done:
    COPY EX1, A1
    JMP pwi_end
pwi_cancel:
    LDI.DW EX1, 0xFFFFFFFF
pwi_end:
    POP A2
    POP A1
    POP EX7
    POP IX
    RET

pw_compare:                     ; IX, IY = 32-byte buffers. EX1 = 1 if equal
    PUSH IX
    PUSH IY
    PUSH EX2
    PUSH EX3
    PUSH A1
    PUSH A2
    XOR A1, A1
    LDI.DW A2, 32
pwc_l:
    LOD.B XL2, [IX:A1]
    LOD.B XL3, [IY:A1]
    CMP XL2, XL3
    JMP.NE pwc_ne
    INC A1
    DEC A2
    JMP.NZ pwc_l
    LDI.DW EX1, 1
    JMP pwc_end
pwc_ne:
    XOR EX1, EX1
pwc_end:
    POP A2
    POP A1
    POP EX3
    POP EX2
    POP IY
    POP IX
    RET

pw_set_dialog:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A1
    LDI.DW EX1, 34
    LDI.DW EX2, 3
    LDI.DW EX4, 0x1F
    CALL print_window
    COPY EX1, A0
    COPY EX2, A1
    CALL gotoxy
    LDI.DW IX, s_pw_new
    CALL print_string_nt
    COPY EX1, A0
    COPY EX2, A1
    INC EX2
    INC EX2
    CALL gotoxy
    LDI.DW IX, s_pw_hint
    CALL print_string_nt
    COPY EX1, A0
    COPY EX2, A1
    INC EX2
    CALL gotoxy
    LDI.DW IX, pw_buf1
    CALL pw_input
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E pwsd_close
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    COPY EX1, A0
    COPY EX2, A1
    LDI.DW EX3, 34
    LDI.DW EX4, 2
    CALL fill_rect
    COPY EX1, A0
    COPY EX2, A1
    CALL gotoxy
    LDI.DW IX, s_pw_conf
    CALL print_string_nt
    COPY EX1, A0
    COPY EX2, A1
    INC EX2
    CALL gotoxy
    LDI.DW IX, pw_buf2
    CALL pw_input
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E pwsd_close
    LDI.DW IX, pw_buf1
    LDI.DW IY, pw_buf2
    CALL pw_compare
    CMP EX1, R0
    JMP.E pwsd_mismatch
    PUSH A0
    LDI.DW IX, pw_buf1
    LDI.DW IY, cmos_temp
    LDI.DW A0, 32
    CALL copy_block
    POP A0
    LDI.DW IX, s_pw_ok
    JMP pwsd_msg
pwsd_mismatch:
    LDI.DW IX, s_pw_bad
pwsd_msg:
    PUSH IX
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    COPY EX1, A0
    COPY EX2, A1
    INC EX2
    INC EX2
    LDI.DW EX3, 34
    LDI.DW EX4, 1
    CALL fill_rect
    COPY EX1, A0
    COPY EX2, A1
    INC EX2
    INC EX2
    CALL gotoxy
    POP IX
    CALL print_string_nt
    CALL wait_key
pwsd_close:
    POP A1
    POP A0
    POP IY
    POP IX
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

pw_verify_once:                 ; EX1 = 1 match, 0 mismatch, -1 Esc
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A1
    LDI.DW EX1, 34
    LDI.DW EX2, 2
    LDI.DW EX4, 0x1F
    CALL print_window
    COPY EX1, A0
    COPY EX2, A1
    CALL gotoxy
    LDI.DW IX, s_pw_enter
    CALL print_string_nt
    COPY EX1, A0
    COPY EX2, A1
    INC EX2
    CALL gotoxy
    LDI.DW IX, pw_buf1
    CALL pw_input
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E pwv_end
    LDI.DW IX, pw_buf1
    LDI.DW IY, 0x00010C00
    CALL pw_compare
pwv_end:
    POP A1
    POP A0
    POP IY
    POP IX
    POP EX4
    POP EX3
    POP EX2
    RET

pw_gate:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000001
    AND EX1, EX2
    CMP EX1, R0
    JMP.E pwg_pass
    CALL pw_is_set
    CMP EX1, R0
    JMP.E pwg_pass
    LDI.DW A7, 3
pwg_try:
    CALL pw_verify_once
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E init
    CMP EX1, R0
    JMP.NE pwg_pass
    LDI.DW IX, beep_err_pw
    CALL psg_play
    DEC A7
    JMP.NZ pwg_try
    JMP init
pwg_pass:
    RET

pwreq_str:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000001
    AND EX1, EX2
    CMP EX1, R0
    JMP.E pwrq_off
    XOR A4, A4
    JMP pwrq_pick
pwrq_off:
    LDI.DW A4, 1
pwrq_pick:
    LSL A4, 2
    LDI.DW IX, onoff_names
    ADD IX, A4
    LOD.DW A4, [IX]
    RET

pwstate_str:
    CALL pw_is_set
    CMP EX1, R0
    JMP.E pws_none
    XOR A4, A4
    JMP pws_pick
pws_none:
    LDI.DW A4, 1
pws_pick:
    LSL A4, 2
    LDI.DW IX, pwstate_names
    ADD IX, A4
    LOD.DW A4, [IX]
    RET

; -----------------------------------------------------------------------------
; UI primitives
; -----------------------------------------------------------------------------
clear_screen:
    LDI.B XL1, 0x01
    STR.B XL1, [0x00020019]
    RET

gotoxy:
    STR.DW EX1, [0x00020068]
    STR.DW EX2, [0x0002006C]
    RET

draw_box:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    COPY EX5, EX1
    COPY EX6, EX2
    COPY EX7, EX3
    CALL gotoxy
    LOD.B XL1, [ch_dtl]
    STR.B XL1, [0x00020018]
    INC EX1
    DEC EX3
    DEC EX3
    LOD.B XL1, [ch_dh]
db_top_loop:
    STR.B XL1, [0x00020018]
    DEC EX3
    JMP.NZ db_top_loop
    COPY EX1, EX5
    ADD EX1, EX7
    DEC EX1
    CALL gotoxy
    LOD.B XL1, [ch_dtr]
    STR.B XL1, [0x00020018]
    COPY EX3, EX4
    DEC EX3
    DEC EX3
    COPY EX2, EX6
db_v_loop:
    INC EX2
    COPY EX1, EX5
    CALL gotoxy
    LOD.B XL1, [ch_dv]
    STR.B XL1, [0x00020018]
    COPY EX1, EX5
    ADD EX1, EX7
    DEC EX1
    CALL gotoxy
    LOD.B XL1, [ch_dv]
    STR.B XL1, [0x00020018]
    DEC EX3
    JMP.NZ db_v_loop
    COPY EX1, EX5
    COPY EX2, EX6
    ADD EX2, EX4
    DEC EX2
    CALL gotoxy
    LOD.B XL1, [ch_dbl]
    STR.B XL1, [0x00020018]
    INC EX1
    COPY EX3, EX7
    DEC EX3
    DEC EX3
    LOD.B XL1, [ch_dh]
db_bot_loop:
    STR.B XL1, [0x00020018]
    DEC EX3
    JMP.NZ db_bot_loop
    COPY EX1, EX5
    ADD EX1, EX7
    DEC EX1
    COPY EX2, EX6
    ADD EX2, EX4
    DEC EX2
    CALL gotoxy
    LOD.B XL1, [ch_dbr]
    STR.B XL1, [0x00020018]
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

draw_table_sep:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    CALL gotoxy
    LOD.B XL1, [ch_dlj]
    STR.B XL1, [0x00020018]
    INC EX1
    DEC EX3
    DEC EX3
    LOD.B XL1, [ch_dh]
dts_loop:
    STR.B XL1, [0x00020018]
    DEC EX3
    JMP.NZ dts_loop
    LOD.B XL1, [ch_drj]
    STR.B XL1, [0x00020018]
    POP EX3
    POP EX2
    POP EX1
    RET

fill_rect:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    COPY EX5, EX2
    COPY EX6, EX3
fr_row:
    COPY EX2, EX5
    CALL gotoxy
    PUSH EX1
    COPY EX3, EX6
fr_col:
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    DEC EX3
    JMP.NZ fr_col
    POP EX1
    INC EX5
    DEC EX4
    JMP.NZ fr_row
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

print_at:
    PUSH EX1
    PUSH EX2
    CALL gotoxy
    CALL print_string_nt
    POP EX2
    POP EX1
    RET

print_hex_digit:
    CMP.B XL1, 10
    JMP.GE phd_letter
    ADD.B XL1, 0x30
    JMP phd_out
phd_letter:
    ADD.B XL1, 0x37
phd_out:
    STR.B XL1, [0x00020018]
    RET

print_byte_hex:
    PUSH EX1
    PUSH EX2
    PUSH EX5
    COPY EX5, EX1
    LDI.DW EX2, 0x0000000F
    LSR EX1, 4
    AND EX1, EX2
    CALL print_hex_digit
    COPY EX1, EX5
    AND EX1, EX2
    CALL print_hex_digit
    POP EX5
    POP EX2
    POP EX1
    RET

print_word_hex:
    PUSH EX1
    PUSH EX2
    PUSH EX5
    COPY EX5, EX1
    LDI.DW EX2, 0x0000000F
    LSR EX1, 12
    AND EX1, EX2
    CALL print_hex_digit
    COPY EX1, EX5
    LSR EX1, 8
    AND EX1, EX2
    CALL print_hex_digit
    COPY EX1, EX5
    LSR EX1, 4
    AND EX1, EX2
    CALL print_hex_digit
    COPY EX1, EX5
    AND EX1, EX2
    CALL print_hex_digit
    POP EX5
    POP EX2
    POP EX1
    RET

print_dword_hex:
    PUSH EX1
    PUSH EX5
    COPY EX5, EX1
    LSR EX1, 16
    CALL print_word_hex
    COPY EX1, EX5
    CALL print_word_hex
    POP EX5
    POP EX1
    RET
print_string_nt:
    PUSH IX
    PUSH EX1
psnt_loop:
    LOD.B XL1, [IX]
    CMP.B XL1, 0
    JMP.EQ psnt_done
    STR.B XL1, [0x00020018]
    INC IX
    JMP psnt_loop
psnt_done:
    POP EX1
    POP IX
    RET

print_udw:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    XOR EX4, EX4
    COPY EX3, EX1
pu_loop:
    XOR FL, FL
    INC EX4
    COPY EX2, EX3
    DIV.DW EX3, 10
    REM.DW EX2, 10
    COPY EX1, EX2
    ADD.B XL1, 0x30
    PUSH XL1
    CMP.DW EX3, 0
    JMP.NZ pu_loop
pu_out:
    DEC EX4
    POP XL1
    STR.B XL1, [0x00020018]
    JMP.NZ pu_out
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

print_unary:                    ; XL7 = char, XL6 = count
    PUSH FL
    PUSH EX6
    PUSH EX7
    CMP.B XL6, 0
    JMP.E pun_done
pun_l:
    STR.B XL7, [0x00020018]
    DEC XL6
    JMP.NZ pun_l
pun_done:
    POP EX7
    POP EX6
    POP FL
    RET

print_window:                   ; EX1=w EX2=h EX4=attr -> A0,A1 inner origin
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH A2
    PUSH A3
    PUSH A4
    COPY A2, EX1
    COPY A3, EX2
    STR.B XL4, [0x0002001B]
    LOD.DW EX5, [0x00020060]
    LOD.DW EX6, [0x00020064]
    COPY EX3, EX1
    INC EX3
    INC EX3
    COPY EX7, EX2
    INC EX7
    INC EX7
    SUB EX5, EX3
    LSR EX5, 1
    SUB EX6, EX7
    LSR EX6, 1
    COPY A0, EX5
    COPY A1, EX6
    COPY EX1, A0
    COPY EX2, A1
    CALL gotoxy
    LDI.B XL1, 0xDA
    STR.B XL1, [0x00020018]
    LDI.B XL7, 0xC4
    COPY EX6, A2
    CALL print_unary
    LDI.B XL1, 0xBF
    STR.B XL1, [0x00020018]
    COPY A4, A3
pw_row:
    INC A1
    COPY EX1, A0
    COPY EX2, A1
    CALL gotoxy
    LDI.B XL1, 0xB3
    STR.B XL1, [0x00020018]
    LDI.B XL7, 0x20
    COPY EX6, A2
    CALL print_unary
    LDI.B XL1, 0xB3
    STR.B XL1, [0x00020018]
    DEC A4
    JMP.NZ pw_row
    INC A1
    COPY EX1, A0
    COPY EX2, A1
    CALL gotoxy
    LDI.B XL1, 0xC0
    STR.B XL1, [0x00020018]
    LDI.B XL7, 0xC4
    COPY EX6, A2
    CALL print_unary
    LDI.B XL1, 0xD9
    STR.B XL1, [0x00020018]
    INC A0
    SUB A1, A3
    POP A4
    POP A3
    POP A2
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

vd_at:                          ; A0,A1 = inner origin; A2 = row; EX3 = col
    PUSH EX1
    PUSH EX2
    COPY EX1, A0
    ADD EX1, EX3
    COPY EX2, A1
    ADD EX2, A2
    CALL gotoxy
    POP EX2
    POP EX1
    RET

draw_device_table:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH A0
    PUSH A3
    PUSH A7
    LDI.DW EX1, 2
    LDI.DW EX2, 5
    LDI.DW EX3, 35
    LDI.DW EX4, 10
    CALL draw_box
    LDI.DW EX1, 10
    LDI.DW EX2, 6
    LDI.DW IX, msg_dev_list
    CALL print_at
    LDI.DW EX1, 2
    LDI.DW EX2, 7
    LDI.DW EX3, 35
    CALL draw_table_sep
    LDI.DW EX1, 3
    LDI.DW EX2, 8
    LDI.DW IX, msg_dev_header
    CALL print_at
    LDI.DW EX1, 2
    LDI.DW EX2, 9
    LDI.DW EX3, 35
    CALL draw_table_sep
    LDI.DW A7, 1
    LDI.DW A3, 4
ddt_slot_loop:
    LDI.DW EX1, 3
    LDI.DW EX2, 9
    ADD EX2, A7
    CALL gotoxy
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    COPY EX1, A7
    CALL print_word_hex
    COPY IY, A7
    DEC IY
    STR.DW IY, [0x00020116]
    LDI.DW IY, 0x00020100
    LOD.DW EX6, [IY]
    COPY A0, EX6
    LDI.B XL7, 0x20
    LDI.B XL6, 3
    CALL print_unary
    COPY EX1, A0
    LSR EX1, 8
    CALL print_byte_hex
    LDI.B XL7, 0x20
    LDI.B XL6, 4
    CALL print_unary
    COPY EX1, A0
    LSR EX1, 16
    CALL print_byte_hex
    LDI.B XL7, 0x20
    LDI.B XL6, 4
    CALL print_unary
    COPY EX1, A0
    CALL print_byte_hex
    LDI.B XL7, 0x20
    LDI.B XL6, 4
    CALL print_unary
    LDI.DW EX5, 0x000000FF
    COPY EX1, A0
    AND EX1, EX5
    CMP EX1, R0
    JMP.EQ ddt_no_drive
    COPY EX1, A0
    LSR EX1, 8
    AND EX1, EX5
    LDI.DW EX5, 6
    CMP EX1, EX5
    JMP.GE ddt_unknown_class
    LDI.DW EX5, class_table
    LSL EX1, 2
    ADD EX5, EX1
    LOD.DW IX, [EX5]
    JMP ddt_print_name
ddt_no_drive:
    LDI.DW IX, msg_none
    JMP ddt_print_name
ddt_unknown_class:
    LDI.DW IX, msg_unknown
ddt_print_name:
    CALL print_string_nt
    INC A7
    DEC A3
    JMP.NZ ddt_slot_loop
    POP A7
    POP A3
    POP A0
    POP IX
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

wait_for_boot_key:
    PUSH EX7
    LDI.DW EX7, 4000
    STR.DW EX7, [0x00020031]
wbk_loop:
    LOD.B EX7, [0x0002000B]
    CMP.B XL7, 0x7F
    JMP.E wbk_del
    CMP.B XL7, 0x09
    JMP.E wbk_tab
    CMP.B XL7, 0x0D
    JMP.E wbk_default
    CMP.B XL7, 0x1B
    JMP.E wbk_default
    LOD.DW EX7, [0x00020031]
    CMP.DW EX7, 1000
    JMP.GR wbk_loop
    LDI.DW EX1, 0
    POP EX7
    RET
wbk_del:
    LDI.DW EX1, 1
    POP EX7
    RET
wbk_tab:
    LDI.DW EX1, 2
    POP EX7
    RET
wbk_default:
    LDI.DW EX1, 0
    POP EX7
    RET

wait_key:
    LOD.B EX7, [0x0002000B]
    CMP.B XL7, 0
    JMP.E wait_key
    RET

; -----------------------------------------------------------------------------
; BIOS SETUP - FBIOS layout, partial redraw.
; EX5 = selected row, setup_tab = active tab.
; Rows are table-driven: (label ptr, value helper ptr).
; Helper returns A4: 0 = nothing, 1 = already printed, else string for [value].
; -----------------------------------------------------------------------------
setup_calc_layout:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    LOD.DW EX1, [0x00020060]
    LOD.DW EX2, [0x00020064]
    STR.DW EX1, [setup_screen_w]
    STR.DW EX2, [setup_screen_h]
    STR.DW EX1, [setup_frame_w]
    COPY EX3, EX1
    LDI.DW EX1, 2
    SUB EX3, EX1
    STR.DW EX3, [setup_inner_w]
    LOD.DW EX3, [setup_screen_h]
    LDI.DW EX1, 3
    SUB EX3, EX1
    STR.DW EX3, [setup_frame_h]
    LOD.DW EX3, [setup_screen_h]
    DEC EX3
    STR.DW EX3, [setup_help_y]
    LOD.DW EX3, [setup_screen_w]
    LDI.DW EX1, 21
    SUB EX3, EX1
    LSR EX3, 1
    STR.DW EX3, [setup_title_x]
    POP EX3
    POP EX2
    POP EX1
    RET

setup_enter:
    CALL logo_restore
    CALL pw_gate
    CALL cmos_load
    STR.DW R0, [setup_tab]
    XOR EX5, EX5
    JMP setup_menu

setup_menu:                     ; full draw (entry / after dialogs)
    LDI.B XL2, 0x30
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    CALL setup_calc_layout
    LDI.DW EX1, 0
    LDI.DW EX2, 0
    LOD.DW EX3, [setup_screen_w]
    LDI.DW EX4, 1
    CALL fill_rect
    LOD.DW EX1, [setup_title_x]
    LDI.DW EX2, 0
    LDI.DW IX, msg_setup_title
    CALL print_at
    CALL setup_draw_tabs
    LDI.B XL2, 0x71
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 0
    LDI.DW EX2, 2
    LOD.DW EX3, [setup_frame_w]
    LOD.DW EX4, [setup_frame_h]
    CALL draw_box
    LDI.DW EX1, 1
    LDI.DW EX2, 3
    LOD.DW EX3, [setup_inner_w]
    LOD.DW EX4, [setup_frame_h]
    DEC EX4
    DEC EX4
    CALL fill_rect
    CALL setup_draw_content
    LDI.B XL2, 0x30
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 0
    LOD.DW EX2, [setup_help_y]
    LOD.DW EX3, [setup_screen_w]
    LDI.DW EX4, 1
    CALL fill_rect
    LDI.DW EX1, 0
    LOD.DW EX2, [setup_help_y]
    LDI.DW IX, msg_setup_help
    CALL print_at
    JMP setup_wait_key

setup_draw_tabs:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH IX
    PUSH A0
    PUSH A1
    PUSH A3
    PUSH A4
    LDI.B XL2, 0x17
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 0
    LDI.DW EX2, 1
    LOD.DW EX3, [setup_screen_w]
    LDI.DW EX4, 1
    CALL fill_rect
    LDI.DW EX1, 0
    LDI.DW EX2, 1
    CALL gotoxy
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    LDI.DW A0, 1
    XOR A1, A1
sdt_loop:
    COPY EX3, A1
    LDI.DW IX, tab_widths
    ADD IX, EX3
    XOR EX1, EX1
    LOD.B XL1, [IX]
    COPY A4, EX1
    LOD.DW A3, [setup_tab]
    CMP A1, A3
    JMP.NE sdt_inact
    LDI.B XL2, 0x71
    JMP sdt_attr
sdt_inact:
    LDI.B XL2, 0x17
sdt_attr:
    STR.B XL2, [0x0002001B]
    COPY EX1, A0
    LDI.DW EX2, 1
    CALL gotoxy
    COPY EX3, A1
    LSL EX3, 2
    LDI.DW IX, tab_names
    ADD IX, EX3
    LOD.DW IX, [IX]
    CALL print_string_nt
    ADD A0, A4
    INC A1
    LDI.DW EX2, 5
    CMP A1, EX2
    JMP.NE sdt_loop
    POP A4
    POP A3
    POP A1
    POP A0
    POP IX
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

setup_rowmax:                   ; EX1 = max row index of current tab
    PUSH IX
    LOD.DW EX1, [setup_tab]
    LDI.DW IX, rowmax_tab
    ADD IX, EX1
    XOR EX1, EX1
    LOD.B XL1, [IX]
    POP IX
    RET

setup_draw_content:             ; all rows of current tab
    PUSH EX6
    PUSH EX7
    CALL setup_rowmax
    COPY EX7, EX1
    XOR EX6, EX6
sdc_loop:
    CALL setup_draw_row
    CMP EX6, EX7
    JMP.GE sdc_done
    INC EX6
    JMP sdc_loop
sdc_done:
    POP EX7
    POP EX6
    RET

setup_content_full:             ; clear row block, then redraw all rows
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    LDI.B XL2, 0x71
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 1
    LDI.DW EX2, 3
    LOD.DW EX3, [setup_inner_w]
    LDI.DW EX4, 4
    CALL fill_rect
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    CALL setup_draw_content
    RET

setup_draw_row:                 ; EX6 = row index
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH A4
    PUSH A5
    PUSH A6
    PUSH A7
    ; clear this row
    LDI.B XL2, 0x71
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 1
    COPY EX2, EX6
    LDI.DW EX7, 3
    ADD EX2, EX7
    LOD.DW EX3, [setup_inner_w]
    LDI.DW EX4, 1
    CALL fill_rect
    ; descriptor
    LOD.DW EX1, [setup_tab]
    LSL EX1, 2
    LDI.DW IX, row_tables
    ADD IX, EX1
    LOD.DW IX, [IX]
    COPY EX2, EX6
    LSL EX2, 3
    ADD IX, EX2
    LOD.DW A7, [IX]
    LOD.DW A6, [IX+4]
    STR.DW R0, [row_dim]
    LOD.DW EX1, [setup_tab]
    LDI.DW EX2, 2
    CMP EX1, EX2
    JMP.NE sdr_draw
    LDI.DW EX2, 2
    CMP EX6, EX2
    JMP.NE sdr_draw
    CALL sig_bypassed
    CMP EX1, R0
    JMP.NE sdr_draw
    LDI.DW EX1, 1
    STR.DW EX1, [row_dim]
sdr_draw:
    ; label
    COPY IX, A7
    CALL setup_line
    ; value
    CMP A6, R0
    JMP.E sdr_done
    CALLR A6
    CMP A4, R0
    JMP.E sdr_done
    LDI.DW EX2, 1
    CMP A4, EX2
    JMP.E sdr_done
    CALL setup_value
sdr_done:
    POP A7
    POP A6
    POP A5
    POP A4
    POP IX
    POP EX7
    POP EX6
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

setup_refresh_cur:
    PUSH EX6
    COPY EX6, EX5
    CALL setup_draw_row
    POP EX6
    RET

setup_refresh_two:              ; A5 = old row, EX5 = new row
    PUSH EX6
    COPY EX6, A5
    CALL setup_draw_row
    COPY EX6, EX5
    CALL setup_draw_row
    POP EX6
    RET

setup_line:                     ; EX6 = row, IX = text
    PUSH EX1
    PUSH EX2
    PUSH EX7
    PUSH IX
    CMP EX6, EX5
    JMP.NE sl_notsel
    LDI.B XL2, 0x7F
    JMP sl_attr
sl_notsel:
    LOD.DW EX1, [row_dim]
    CMP EX1, R0
    JMP.E sl_norm
    LDI.B XL2, 0x78
    JMP sl_attr
sl_norm:
    LDI.B XL2, 0x71
sl_attr:
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 4
    COPY EX2, EX6
    LDI.DW EX7, 3
    ADD EX2, EX7
    CALL gotoxy
    CALL print_string_nt
    POP IX
    POP EX7
    POP EX2
    POP EX1
    RET

setup_value:                    ; A4 = string, printed as [value]
    PUSH IX
    COPY IX, A4
    CALL print_string_nt
    LDI.DW IX, s_close
    CALL print_string_nt
    POP IX
    RET

h_mem:                          ; prints number + KB, returns A4=1
    LOD.DW EX1, [0x0002000C]
    LSR EX1, 10
    CALL print_udw
    LDI.DW IX, s_kb
    CALL print_string_nt
    LDI.DW A4, 1
    RET

adv_vmode_str:
    PUSH A5
    LOD.B XL1, [cmos_video]
    XOR A5, A5
avs_loop:
    LDI.DW IX, video_vals
    ADD IX, A5
    LOD.B XL2, [IX]
    CMP XL1, XL2
    JMP.E avs_found
    INC A5
    LDI.DW EX2, 5
    CMP A5, EX2
    JMP.NE avs_loop
    XOR A5, A5
avs_found:
    COPY EX1, A5
    LSL EX1, 2
    LDI.DW IX, video_names
    ADD IX, EX1
    LOD.DW A4, [IX]
    POP A5
    RET

flag_str_logo:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000002
    AND EX1, EX2
    CMP EX1, R0
    JMP.E fsl_on
    LDI.DW A4, 1
    JMP fs_pick
fsl_on:
    XOR A4, A4
fs_pick:
    LSL A4, 2
    LDI.DW IX, onoff_names
    ADD IX, A4
    LOD.DW A4, [IX]
    RET

flag_str_beep:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000004
    AND EX1, EX2
    CMP EX1, R0
    JMP.E fsb_on
    LDI.DW A4, 1
    JMP fs_pick
fsb_on:
    XOR A4, A4
    JMP fs_pick

sig_bypassed:
    PUSH EX2
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000030
    AND EX1, EX2
    CMP EX1, EX2
    JMP.E sb_yes
    XOR EX1, EX1
    JMP sb_done
sb_yes:
    LDI.DW EX1, 1
sb_done:
    POP EX2
    RET

legacy_str:
    PUSH EX1
    CALL sig_bypassed
    CMP EX1, R0
    JMP.E lg_na
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000040
    AND EX1, EX2
    CMP EX1, R0
    JMP.E lg_off
    XOR A4, A4
    JMP lg_pick
lg_off:
    LDI.DW A4, 1
lg_pick:
    LSL A4, 2
    LDI.DW IX, onoff_names
    ADD IX, A4
    LOD.DW A4, [IX]
    JMP lg_done
lg_na:
    LDI.DW A4, msg_na
lg_done:
    POP EX1
    RET

sig_str:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000030
    AND EX1, EX2
    CMP EX1, EX2
    JMP.E ssg_off
    XOR A4, A4
    JMP ssg_pick
ssg_off:
    LDI.DW A4, 1
ssg_pick:
    LSL A4, 2
    LDI.DW IX, sig_names
    ADD IX, A4
    LOD.DW A4, [IX]
    RET

drv_str:
    LOD.DW EX1, [cmos_bootdrv]
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E ds_auto
    INC EX1
    JMP ds_have
ds_auto:
    XOR EX1, EX1
ds_have:
    LSL EX1, 2
    LDI.DW IX, drv_names
    ADD IX, EX1
    LOD.DW A4, [IX]
    RET

setup_wait_key:
    CALL wait_key
    CMP.B XL7, 0x4B
    JMP.E sw_left
    CMP.B XL7, 0x4D
    JMP.E sw_right
    CMP.B XL7, 0x48
    JMP.E sw_up
    CMP.B XL7, 0x50
    JMP.E sw_down
    CMP.B XL7, 0x0D
    JMP.E sw_enter
    CMP.B XL7, 0x1B
    JMP.E setup_exit_nosave
    JMP setup_wait_key

sw_left:
    LOD.DW EX1, [setup_tab]
    CMP EX1, R0
    JMP.E swl_wrap
    DEC EX1
    STR.DW EX1, [setup_tab]
    JMP sw_tabdone
swl_wrap:
    LDI.DW EX1, 4
    STR.DW EX1, [setup_tab]
    JMP sw_tabdone
sw_right:
    LOD.DW EX1, [setup_tab]
    LDI.DW EX2, 4
    CMP EX1, EX2
    JMP.E swr_wrap
    INC EX1
    STR.DW EX1, [setup_tab]
    JMP sw_tabdone
swr_wrap:
    STR.DW R0, [setup_tab]
sw_tabdone:
    XOR EX5, EX5
    CALL setup_draw_tabs
    CALL setup_content_full
    JMP setup_wait_key

sw_up:
    CMP EX5, R0
    JMP.E setup_wait_key
    COPY A5, EX5
    DEC EX5
    CALL setup_refresh_two
    JMP setup_wait_key
sw_down:
    CALL setup_rowmax
    CMP EX5, EX1
    JMP.GE setup_wait_key
    COPY A5, EX5
    INC EX5
    CALL setup_refresh_two
    JMP setup_wait_key

sw_enter:
    LOD.DW EX1, [setup_tab]
    CMP EX1, R0
    JMP.E setup_wait_key
    LDI.DW EX2, 1
    CMP EX1, EX2
    JMP.E se_adv
    LDI.DW EX2, 2
    CMP EX1, EX2
    JMP.E se_boot
    LDI.DW EX2, 3
    CMP EX1, EX2
    JMP.E se_sec
    CMP EX5, R0
    JMP.E setup_exit_nosave
    JMP setup_exit_save

se_adv:
    CMP EX5, R0
    JMP.E se_adv_freq
    LDI.DW EX2, 1
    CMP EX5, EX2
    JMP.E se_adv_vmode
    LDI.DW EX2, 2
    CMP EX5, EX2
    JMP.E se_adv_logo
    JMP se_adv_beep
se_adv_freq:
    CALL rdump_dialog
    JMP setup_menu
se_adv_vmode:
    CALL sel_mode
    JMP setup_menu
se_adv_logo:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000002
    XOR EX1, EX2
    STR.DW EX1, [cmos_params]
    CALL setup_refresh_cur
    JMP setup_wait_key
se_adv_beep:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000004
    XOR EX1, EX2
    STR.DW EX1, [cmos_params]
    CALL setup_refresh_cur
    JMP setup_wait_key

se_boot:
    CMP EX5, R0
    JMP.E se_boot_drv
    LDI.DW EX2, 1
    CMP EX5, EX2
    JMP.E se_boot_sig
    LDI.DW EX2, 2
    CMP EX5, EX2
    JMP.E se_boot_legacy
    JMP setup_view_disks
se_boot_drv:
    CALL sel_drive
    JMP setup_menu
se_boot_sig:
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000030
    XOR EX1, EX2
    COPY EX3, EX1
    AND EX3, EX2
    CMP EX3, EX2
    JMP.E sbs_store
    LDI.DW EX3, 0xFFFFFFBF
    AND EX1, EX3
sbs_store:
    STR.DW EX1, [cmos_params]
    CALL setup_refresh_cur
    LDI.DW EX6, 2
    CALL setup_draw_row
    JMP setup_wait_key
se_boot_legacy:
    CALL sig_bypassed
    CMP EX1, R0
    JMP.E setup_wait_key
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000040
    COPY EX3, EX1
    AND EX3, EX2
    CMP EX3, R0
    JMP.NE sbl_off
    CALL legacy_warn
    CMP EX1, R0
    JMP.E setup_menu
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000040
    XOR EX1, EX2
    STR.DW EX1, [cmos_params]
    JMP setup_menu
sbl_off:
    XOR EX1, EX2
    STR.DW EX1, [cmos_params]
    CALL setup_refresh_cur
    JMP setup_wait_key

se_sec:
    CMP EX5, R0
    JMP.E se_sec_set
    LOD.DW EX1, [cmos_params]
    LDI.DW EX2, 0x00000001
    XOR EX1, EX2
    STR.DW EX1, [cmos_params]
    CALL setup_refresh_cur
    JMP setup_wait_key
se_sec_set:
    CALL pw_set_dialog
    JMP setup_menu

setup_view_disks:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX7
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A1
    PUSH A2
    CALL bm_probe_all
    LDI.DW EX1, 38
    LDI.DW EX2, 7
    LDI.DW EX4, 0x1F
    CALL print_window
    ; header
    XOR A2, A2
    XOR EX3, EX3
    CALL vd_at
    LDI.DW IX, vd_hdr
    CALL print_string_nt
    LDI.DW IY, bm_stat
    LDI.DW A2, 1
vd_row:
    LOD.DW EX7, [IY]
    CMP EX7, R0
    JMP.E vd_dim
    LDI.B XL2, 0x1F
    JMP vd_attr
vd_dim:
    LDI.B XL2, 0x17
vd_attr:
    STR.B XL2, [0x0002001B]
    ; drive name
    XOR EX3, EX3
    CALL vd_at
    COPY EX1, A2
    DEC EX1
    LSL EX1, 2
    LDI.DW IX, boot_item_table
    ADD IX, EX1
    LOD.DW IX, [IX]
    CALL print_string_nt
    ; sectors
    LDI.DW EX3, 9
    CALL vd_at
    LOD.DW EX7, [IY]
    CMP EX7, R0
    JMP.E vd_nosize
    COPY EX1, A2
    DEC EX1
    STR.DW EX1, [0x00020116]
    LOD.DW EX1, [0x00020118]
    CALL print_udw
    JMP vd_media
vd_nosize:
    LDI.DW IX, bm_dash
    CALL print_string_nt
vd_media:
    LDI.DW EX3, 20
    CALL vd_at
    LOD.DW EX7, [IY]
    CMP EX7, R0
    JMP.E vd_empty
    LDI.DW IX, bm_present
    JMP vd_mprint
vd_empty:
    LDI.DW IX, bm_empty_s
vd_mprint:
    CALL print_string_nt
    ; boot flag
    LDI.DW EX3, 30
    CALL vd_at
    LOD.DW EX7, [IY]
    LDI.DW EX3, 2
    CMP EX7, EX3
    JMP.E vd_boot
    LDI.DW IX, bm_dash
    JMP vd_bprint
vd_boot:
    LDI.DW IX, bm_boot_s
vd_bprint:
    CALL print_string_nt
    ADD.DW IY, 4
    INC A2
    LDI.DW EX7, 5
    CMP A2, EX7
    JMP.NE vd_row
    ; hint
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    LDI.DW A2, 6
    XOR EX3, EX3
    CALL vd_at
    LDI.DW IX, msg_press_any_key
    CALL print_string_nt
    CALL wait_key
    POP A2
    POP A1
    POP A0
    POP IY
    POP IX
    POP EX7
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    JMP setup_menu

sel_mode:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH A0
    PUSH A1
    PUSH A2
    PUSH A5
    LOD.B XL1, [cmos_video]
    XOR A5, A5
sm_find:
    LDI.DW IX, video_vals
    ADD IX, A5
    LOD.B XL2, [IX]
    CMP XL1, XL2
    JMP.E sm_found
    INC A5
    LDI.DW EX2, 5
    CMP A5, EX2
    JMP.NE sm_find
    XOR A5, A5
sm_found:
    LDI.DW EX1, 34
    LDI.DW EX2, 6
    LDI.DW EX4, 0x1F
    CALL print_window
sm_redraw:
    XOR A2, A2
sm_row:
    CMP A2, A5
    JMP.NE sm_norm
    LDI.B XL2, 0x70
    JMP sm_attr
sm_norm:
    LDI.B XL2, 0x1F
sm_attr:
    STR.B XL2, [0x0002001B]
    COPY EX1, A0
    COPY EX2, A1
    ADD EX2, A2
    CALL gotoxy
    COPY EX3, A2
    LSL EX3, 2
    LDI.DW IX, selmode_names
    ADD IX, EX3
    LOD.DW IX, [IX]
    CALL print_string_nt
    INC A2
    LDI.DW EX2, 5
    CMP A2, EX2
    JMP.NE sm_row
sm_wait:
    CALL wait_key
    CMP.B XL7, 0x48
    JMP.E sm_up
    CMP.B XL7, 0x50
    JMP.E sm_down
    CMP.B XL7, 0x0D
    JMP.E sm_ok
    CMP.B XL7, 0x1B
    JMP.E sm_end
    JMP sm_wait
sm_up:
    CMP A5, R0
    JMP.E sm_redraw
    DEC A5
    JMP sm_redraw
sm_down:
    LDI.DW EX2, 4
    CMP A5, EX2
    JMP.GE sm_redraw
    INC A5
    JMP sm_redraw
sm_ok:
    LDI.DW IX, video_vals
    ADD IX, A5
    XOR EX1, EX1
    LOD.B XL1, [IX]
    XOR EX2, EX2
    LOD.B XL2, [0x0002001A]
    STR.B XL1, [0x0002001A]
    LOD.B XL3, [0x0002001D]
    STR.B XL2, [0x0002001A]
    LDI.DW EX4, 1
    AND EX3, EX4
    CMP EX3, R0
    JMP.NE sm_invalid
    STR.DW R0, [cmos_video]
    STR.B XL1, [cmos_video]
    JMP sm_end
sm_invalid:
    LDI.B XL2, 0x4F
    STR.B XL2, [0x0002001B]
    COPY EX1, A0
    COPY EX2, A1
    LDI.DW EX3, 5
    ADD EX2, EX3
    CALL gotoxy
    LDI.DW IX, s_nosupport
    CALL print_string_nt
    CALL wait_key
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    COPY EX1, A0
    COPY EX2, A1
    LDI.DW EX3, 5
    ADD EX2, EX3
    LDI.DW EX3, 34
    LDI.DW EX4, 1
    CALL fill_rect
    JMP sm_redraw
sm_end:
    POP A5
    POP A2
    POP A1
    POP A0
    POP IX
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

legacy_warn:
    PUSH EX2
    PUSH EX3
    PUSH IX
    PUSH A0
    PUSH A1
    PUSH A2
    LDI.DW EX1, 50
    LDI.DW EX2, 7
    LDI.DW EX4, 0x4F
    CALL print_window
    XOR A2, A2
    LDI.DW EX3, 17
    CALL vd_at
    LDI.DW IX, lgw_title
    CALL print_string_nt
    LDI.DW A2, 2
    XOR EX3, EX3
    CALL vd_at
    LDI.DW IX, lgw_l1
    CALL print_string_nt
    LDI.DW A2, 3
    XOR EX3, EX3
    CALL vd_at
    LDI.DW IX, lgw_l2
    CALL print_string_nt
    LDI.DW A2, 4
    XOR EX3, EX3
    CALL vd_at
    LDI.DW IX, lgw_l3
    CALL print_string_nt
    LDI.DW A2, 6
    XOR EX3, EX3
    CALL vd_at
    LDI.DW IX, lgw_ask
    CALL print_string_nt
    CALL wait_key
    CMP.B XL7, 'Y'
    JMP.E lgw_yes
    CMP.B XL7, 'y'
    JMP.E lgw_yes
    XOR EX1, EX1
    JMP lgw_done
lgw_yes:
    LDI.DW EX1, 1
lgw_done:
    POP A2
    POP A1
    POP A0
    POP IX
    POP EX3
    POP EX2
    RET

sel_drive:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH A0
    PUSH A1
    PUSH A2
    PUSH A5
    LOD.DW EX1, [cmos_bootdrv]
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E sd_auto0
    INC EX1
    COPY A5, EX1
    JMP sd_have0
sd_auto0:
    XOR A5, A5
sd_have0:
    LDI.DW EX1, 34
    LDI.DW EX2, 5
    LDI.DW EX4, 0x1F
    CALL print_window
sd_redraw:
    XOR A2, A2
sd_row:
    CMP A2, A5
    JMP.NE sd_norm
    LDI.B XL2, 0x70
    JMP sd_attr
sd_norm:
    LDI.B XL2, 0x1F
sd_attr:
    STR.B XL2, [0x0002001B]
    COPY EX1, A0
    COPY EX2, A1
    ADD EX2, A2
    CALL gotoxy
    COPY EX3, A2
    LSL EX3, 2
    LDI.DW IX, drv_names
    ADD IX, EX3
    LOD.DW IX, [IX]
    CALL print_string_nt
    LDI.DW IX, sd_sep
    CALL print_string_nt
    CMP A2, R0
    JMP.E sd_st_auto_row
    COPY EX3, A2
    DEC EX3
    STR.DW EX3, [0x00020116]
    LOD.DW EX3, [0x00020100]
    LDI.DW EX4, 0x000000FF
    AND EX3, EX4
    CMP.B XL3, 0x01
    JMP.NE sd_empty
    LDI.DW IX, sd_st_present
    JMP sd_st_print
sd_empty:
    LDI.DW IX, sd_st_empty
    JMP sd_st_print
sd_st_auto_row:
    LDI.DW IX, sd_st_auto
sd_st_print:
    CALL print_string_nt
    INC A2
    LDI.DW EX2, 5
    CMP A2, EX2
    JMP.NE sd_row
sd_wait:
    CALL wait_key
    CMP.B XL7, 0x48
    JMP.E sd_up
    CMP.B XL7, 0x50
    JMP.E sd_down
    CMP.B XL7, 0x0D
    JMP.E sd_ok
    CMP.B XL7, 0x1B
    JMP.E sd_end
    JMP sd_wait
sd_up:
    CMP A5, R0
    JMP.E sd_redraw
    DEC A5
    JMP sd_redraw
sd_down:
    LDI.DW EX2, 4
    CMP A5, EX2
    JMP.GE sd_redraw
    INC A5
    JMP sd_redraw
sd_ok:
    CMP A5, R0
    JMP.NE sd_ok_drv
    LDI.DW EX1, 0xFFFFFFFF
    STR.DW EX1, [cmos_bootdrv]
    JMP sd_end
sd_ok_drv:
    COPY EX1, A5
    DEC EX1
    STR.DW EX1, [cmos_bootdrv]
sd_end:
    POP A5
    POP A2
    POP A1
    POP A0
    POP IX
    POP EX7
    POP EX6
    POP EX5
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

rdump_dialog:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX7
    PUSH IX
    PUSH A0
    PUSH A1
    LDI.DW EX1, 26
    LDI.DW EX2, 1
    LDI.DW EX4, 0x1F
    CALL print_window
rd_loop:
    COPY EX1, A0
    COPY EX2, A1
    CALL gotoxy
    LDI.DW IX, s_speed
    CALL print_string_nt
    LDI.DW EX1, 2000
    STR.DW EX1, [0x00020031]
    XOR EX2, EX2
rd_count:
    INC EX2
    LOD.B EX7, [0x0002000B]
    CMP.B XL7, 0
    JMP.NE rd_end
    LOD.DW EX1, [0x00020031]
    CMP.DW EX1, 1000
    JMP.GR rd_count
    COPY EX1, EX2
    ADD.DW EX1, 100
    DIV.DW EX1, 143
    CALL print_udw
    LDI.DW IX, s_khz
    CALL print_string_nt
    LDI.DW IX, s_pad
    CALL print_string_nt
    JMP rd_loop
rd_end:
    POP A1
    POP A0
    POP IX
    POP EX7
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

setup_exit_save:
    CALL cmos_save
    JMP setup_exit_nosave

setup_exit_nosave:
    CALL psg_silence
    LDI.B XL2, 0x07
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    JMP init

; -----------------------------------------------------------------------------
; BOOT MENU - informative, cached probe, partial redraw
; -----------------------------------------------------------------------------
bmp_one:                        ; EX7 = drive -> A0 status, A1 signature
    PUSH EX2
    PUSH EX3
    PUSH EX6
    PUSH IX
    PUSH A7
    STR.DW EX7, [0x00020116]
    LOD.DW EX2, [0x00020100]
    LDI.DW EX6, 0x000000FF
    AND EX2, EX6
    CMP.B XL2, 0x01
    JMP.NE bmp_empty
    LDI.DW IX, bm_scratch
    XOR EX2, EX2
    LDI.DW EX3, 1
    LOD.DW A7, [0x00030104]
    CALLR A7
    LOD.DW EX6, [disk_status]
    CMP EX6, R0
    JMP.NE bmp_empty
    LDI.DW IX, bm_scratch
    LOD.DW A1, [IX+4]
    CALL check_bootable
    CMP EX1, R0
    JMP.E bmp_notboot
    LDI.DW A0, 2
    JMP bmp_done
bmp_notboot:
    LDI.DW A0, 1
    JMP bmp_done
bmp_empty:
    XOR A0, A0
    XOR A1, A1
bmp_done:
    POP A7
    POP IX
    POP EX6
    POP EX3
    POP EX2
    RET

bm_probe_all:
    PUSH EX1
    PUSH EX7
    PUSH IX
    PUSH IY
    PUSH A0
    PUSH A1
    PUSH A2
    PUSH A3
    LDI.DW IX, bm_stat
    LDI.DW IY, bm_sig
    XOR A2, A2
    LDI.DW A3, 4
bmpa_loop:
    COPY EX7, A2
    CALL bmp_one
    STR.DW A0, [IX]
    STR.DW A1, [IY]
    ADD.DW IX, 4
    ADD.DW IY, 4
    INC A2
    DEC A3
    JMP.NZ bmpa_loop
    POP A3
    POP A2
    POP A1
    POP A0
    POP IY
    POP IX
    POP EX7
    POP EX1
    RET

bm_draw_row:                    ; EX6 = drive index, EX5 = selection
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH IY
    ; clear row
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 11
    COPY EX2, EX6
    LDI.DW EX7, 10
    ADD EX2, EX7
    LDI.DW EX3, 58
    LDI.DW EX4, 1
    CALL fill_rect
    ; IY = &bm_stat[drive]
    COPY EX3, EX6
    LSL EX3, 2
    LDI.DW IY, bm_stat
    ADD IY, EX3
    LOD.DW EX7, [IY]
    ; attribute
    CMP EX6, EX5
    JMP.NE bmdr_notsel
    LDI.B XL2, 0x70
    JMP bmdr_attr
bmdr_notsel:
    CMP EX7, R0
    JMP.E bmdr_dim
    LDI.B XL2, 0x1F
    JMP bmdr_attr
bmdr_dim:
    LDI.B XL2, 0x17
bmdr_attr:
    STR.B XL2, [0x0002001B]
    ; marker + name (x=12)
    LDI.DW EX1, 12
    COPY EX2, EX6
    LDI.DW EX7, 10
    ADD EX2, EX7
    CALL gotoxy
    LDI.B XL1, 0x20
    CMP EX6, EX5
    JMP.NE bmdr_nomark
    LDI.B XL1, '>'
bmdr_nomark:
    STR.B XL1, [0x00020018]
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    COPY EX3, EX6
    LSL EX3, 2
    LDI.DW IX, boot_item_table
    ADD IX, EX3
    LOD.DW IX, [IX]
    CALL print_string_nt
    ; media (x=22)
    LDI.DW EX1, 22
    COPY EX2, EX6
    LDI.DW EX7, 10
    ADD EX2, EX7
    CALL gotoxy
    LOD.DW EX7, [IY]
    CMP EX7, R0
    JMP.E bmdr_mempty
    LDI.DW IX, bm_present
    JMP bmdr_mprint
bmdr_mempty:
    LDI.DW IX, bm_empty_s
bmdr_mprint:
    CALL print_string_nt
    ; boot flag (x=32)
    LDI.DW EX1, 32
    COPY EX2, EX6
    LDI.DW EX7, 10
    ADD EX2, EX7
    CALL gotoxy
    LOD.DW EX7, [IY]
    LDI.DW EX3, 2
    CMP EX7, EX3
    JMP.E bmdr_boot
    LDI.DW IX, bm_dash
    JMP bmdr_bprint
bmdr_boot:
    LDI.DW IX, bm_boot_s
bmdr_bprint:
    CALL print_string_nt
    ; signature (x=42)
    LDI.DW EX1, 42
    COPY EX2, EX6
    LDI.DW EX7, 10
    ADD EX2, EX7
    CALL gotoxy
    LOD.DW EX7, [IY]
    CMP EX7, R0
    JMP.E bmdr_nosig
    COPY EX3, EX6
    LSL EX3, 2
    LDI.DW IX, bm_sig
    ADD IX, EX3
    LOD.DW EX1, [IX]
    CMP EX1, R0
    JMP.E bmdr_snone
    CALL print_dword_hex
    JMP bmdr_done
bmdr_snone:
    LDI.DW IX, bm_nosig
    CALL print_string_nt
    JMP bmdr_done
bmdr_nosig:
    LDI.DW IX, bm_dash8
    CALL print_string_nt
bmdr_done:
    POP IY
    POP IX
    POP EX7
    POP EX6
    POP EX4
    POP EX3
    POP EX2
    POP EX1
    RET

boot_menu_redraw:
    PUSH EX6
    PUSH EX7
    XOR EX6, EX6
    LDI.DW EX7, 4
bmr_loop:
    CALL bm_draw_row
    INC EX6
    DEC EX7
    JMP.NZ bmr_loop
    POP EX7
    POP EX6
    RET

bm_refresh_two:                 ; A5 = old row, EX5 = new row
    PUSH EX6
    COPY EX6, A5
    CALL bm_draw_row
    COPY EX6, EX5
    CALL bm_draw_row
    POP EX6
    RET

boot_menu:
    CALL logo_restore
    CALL bm_probe_all
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    LDI.DW EX1, 10
    LDI.DW EX2, 5
    LDI.DW EX3, 60
    LDI.DW EX4, 16
    CALL draw_box
    LDI.DW EX1, 12
    LDI.DW EX2, 6
    LDI.DW IX, msg_boot_title
    CALL print_at
    LDI.DW EX1, 10
    LDI.DW EX2, 7
    LDI.DW EX3, 60
    CALL draw_table_sep
    LDI.DW EX1, 12
    LDI.DW EX2, 8
    LDI.DW IX, bm_hdr
    CALL print_at
    LDI.DW EX1, 10
    LDI.DW EX2, 9
    LDI.DW EX3, 60
    CALL draw_table_sep
    LDI.DW EX1, 10
    LDI.DW EX2, 14
    LDI.DW EX3, 60
    CALL draw_table_sep
    LDI.DW EX1, 12
    LDI.DW EX2, 15
    LDI.DW IX, msg_boot_help1
    CALL print_at
    LDI.DW EX1, 12
    LDI.DW EX2, 16
    LDI.DW IX, msg_boot_help2
    CALL print_at
    LDI.DW EX1, 12
    LDI.DW EX2, 17
    LDI.DW IX, msg_boot_help3
    CALL print_at
    XOR EX5, EX5
    CALL boot_menu_redraw
bm_wait_key:
    CALL wait_key
    CMP.B XL7, 0x48
    JMP.E bm_up
    CMP.B XL7, 0x50
    JMP.E bm_down
    CMP.B XL7, 0x0D
    JMP.E bm_select
    CMP.B XL7, 0x1B
    JMP.E bm_default
    JMP bm_wait_key
bm_up:
    CMP EX5, R0
    JMP.E bm_wait_key
    COPY A5, EX5
    DEC EX5
    CALL bm_refresh_two
    JMP bm_wait_key
bm_down:
    LDI.DW EX6, 3
    CMP EX5, EX6
    JMP.GE bm_wait_key
    COPY A5, EX5
    INC EX5
    CALL bm_refresh_two
    JMP bm_wait_key
bm_default:
    LDI.B XL2, 0x07
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    XOR EX1, EX1
    RET
bm_select:
    COPY EX3, EX5
    LSL EX3, 2
    LDI.DW IX, bm_stat
    ADD IX, EX3
    LOD.DW EX6, [IX]
    LDI.DW EX3, 2
    CMP EX6, EX3
    JMP.NE bm_empty_drive
    COPY EX7, EX5
    STR.DW EX7, [0x00020116]
    LDI.B XL2, 0x07
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    LDI.DW EX1, 1
    RET
bm_empty_drive:
    LDI.B XL2, 0x1C
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 12
    LDI.DW EX2, 18
    LDI.DW IX, msg_boot_empty
    CALL print_at
    CALL wait_key
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 12
    LDI.DW EX2, 18
    LDI.DW EX3, 56
    LDI.DW EX4, 1
    CALL fill_rect
    JMP bm_wait_key

.data
; CP437 box-drawing glyphs
ch_dh:  .db 0xCD
ch_dv:  .db 0xBA
ch_dtl: .db 0xC9
ch_dtr: .db 0xBB
ch_dbl: .db 0xC8
ch_dbr: .db 0xBC
ch_dlj: .db 0xCC
ch_drj: .db 0xB9

msg_init:             .db "Init CBIOS v0.4.2", 0
msg_ram:              .db "RAM:", 0
msg_kb:               .db "KB", 0
msg_loading:          .db "Starting system disk . . .", 0
msg_cmos_err:         .db "CMOS checksum error - defaults loaded", 0
msg_dev_list:         .db "Disk drive listing", 0
msg_dev_header:       .db " SLOT   Cid   Vid   Flg   Name  ", 0
msg_none:             .db "None", 0
msg_storage:          .db "Storage", 0
msg_input:            .db "Input", 0
msg_timer:            .db "Timer", 0
msg_rtc:              .db "RTC", 0
msg_video:            .db "Video", 0
msg_unknown:          .db "Unknown", 0
msg_press_del:        .db "DEL=Setup  TAB=Boot Menu  ENTER=Boot", 0
msg_press_any_key:    .db "Press any key...", 0
msg_disk_error:       .db "Disk read error!", 0
msg_timeout:          .db "Disk timeout error!", 0
msg_no_disk:          .db "No bootable disk found!", 0
msg_no_media:         .db "No media in boot drive!", 0
msg_boot_title:       .db "Please select boot device:", 0
msg_boot_help1:       .db "UP and DOWN to move selection", 0
msg_boot_help2:       .db "ENTER to select boot device", 0
msg_boot_help3:       .db "ESC to boot using defaults", 0
msg_boot_empty:       .db "No bootable media in selected drive!", 0
msg_boot_d0:          .db "Disk 0", 0
msg_boot_d1:          .db "Disk 1", 0
msg_boot_d2:          .db "Disk 2", 0
msg_boot_d3:          .db "Disk 3", 0

bm_nosig:             .db "none", 0
bm_hdr:               .db "Drive     Media     Boot      Signature", 0
bm_present:           .db "present", 0
bm_empty_s:           .db "empty", 0
bm_boot_s:            .db "BOOT", 0
bm_dash:              .db "--", 0
bm_dash8:             .db "--------", 0

; ---- SETUP strings ----
msg_setup_title:      .db " CBIOS SETUP UTILITY ", 0
msg_setup_help:       .db " Arrows/Enter/Esc", 0
s_cpu:                .db "CPU      : i80148", 0
s_bios:               .db "BIOS     : CBIOS v0.4.2", 0
s_mem:                .db "Memory   : ", 0
s_kb:                 .db "KB", 0
s_vmode:              .db "> BIOS video mode - [", 0
s_logo:               .db "> POST logo - [", 0
s_beep:               .db "> System beep - [", 0
s_drv:                .db "> Default boot drive - [", 0
s_sig:                .db "> Signature check - [", 0
s_view:               .db "> View disk drives", 0
s_exnos:              .db "> Exit without saving", 0
s_exsav:              .db "> Save and exit", 0
s_close:              .db "]", 0
msg_auto:             .db "Auto", 0
msg_sigON:            .db "ON", 0
msg_sigOFF:           .db "OFF", 0
msg_on:               .db "On", 0
msg_off:              .db "Off", 0
tab_main:             .db " Main ", 0
tab_adv:              .db " Advanced ", 0
tab_boot:             .db " Boot ", 0
tab_sec:              .db " Security ", 0
tab_exit:             .db " Exit ", 0
vm00:                 .db "00h 80x25", 0
vm10:                 .db "10h 40x30", 0
vm11:                 .db "11h 80x60", 0
vm12:                 .db "12h 80x30", 0
vm13:                 .db "13h 100x40", 0
s_freq:               .db "> View CPU frequency", 0
s_speed:              .db "Frequency ~ ", 0
s_khz:                .db " kHz", 0
s_pad:                .db "    ", 0
sd_sep:               .db " - ", 0
sd_st_present:        .db "present", 0
sd_st_empty:          .db "empty", 0
sd_st_auto:           .db "scan 0-3", 0
sm_m00:               .db "80x25 (Mode 00h)                  ", 0
sm_m10:               .db "40x30 (Mode 10h)                  ", 0
sm_m11:               .db "80x60 (Mode 11h)                  ", 0
sm_m12:               .db "80x30 (Mode 12h)                  ", 0
sm_m13:               .db "100x40 (Mode 13h, SCVA)           ", 0
s_setpw:              .db "> BIOS password - [", 0
s_reqpw:              .db "> Request password - [", 0
s_pw_new:             .db "New password (empty=clear):", 0
s_pw_conf:            .db "Confirm password:", 0
s_pw_hint:            .db "Enter=accept  Esc=cancel", 0
s_pw_enter:           .db "Enter password:", 0
s_pw_ok:              .db "Password updated.", 0
s_pw_bad:             .db "Passwords do not match!", 0
pw_set_str:           .db "Set", 0
pw_none_str:          .db "None", 0
s_nosupport:          .db "Mode not supported!", 0
vd_hdr:               .db "Drive    Sectors    Media     Boot", 0
s_legacy:             .db "> Legacy boot entry - [", 0
msg_na:               .db "N/A", 0
lgw_title:            .db "*** WARNING ***", 0
lgw_l1:               .db "Legacy boot entry is for OLD programs ONLY.", 0
lgw_l2:               .db "Modern programs (48-DOS, DWFS) will NOT boot", 0
lgw_l3:               .db "while this option is ON.", 0
lgw_ask:              .db "Enable anyway?  Y = yes, any other key = no", 0

rowmax_tab:           .db 2, 3, 3, 1, 1
rows_main:
    .DD s_cpu,  0
    .DD s_bios, 0
    .DD s_mem,  h_mem
rows_adv:
    .DD s_freq,  0
    .DD s_vmode, adv_vmode_str
    .DD s_logo,  flag_str_logo
    .DD s_beep,  flag_str_beep
rows_boot:
    .DD s_drv,    drv_str
    .DD s_sig,    sig_str
    .DD s_legacy, legacy_str
    .DD s_view,   0
rows_sec:
    .DD s_setpw, pwstate_str
    .DD s_reqpw, pwreq_str
rows_exit:
    .DD s_exnos, 0
    .DD s_exsav, 0
row_tables:
    .DD rows_main
    .DD rows_adv
    .DD rows_boot
    .DD rows_sec
    .DD rows_exit

selmode_names:
    .DD sm_m00
    .DD sm_m10
    .DD sm_m11
    .DD sm_m12
    .DD sm_m13
tab_names:
    .DD tab_main
    .DD tab_adv
    .DD tab_boot
    .DD tab_sec
    .DD tab_exit
tab_widths:           .db 6, 10, 6, 10, 6
pwstate_names:
    .DD pw_set_str
    .DD pw_none_str
onoff_names:
    .DD msg_on
    .DD msg_off
sig_names:
    .DD msg_sigON
    .DD msg_sigOFF
video_names:
    .DD vm00
    .DD vm10
    .DD vm11
    .DD vm12
    .DD vm13
video_vals:           .db 0x00, 0x10, 0x11, 0x12, 0x13
drv_names:
    .DD msg_auto
    .DD msg_boot_d0
    .DD msg_boot_d1
    .DD msg_boot_d2
    .DD msg_boot_d3
boot_item_table:
    .DD msg_boot_d0
    .DD msg_boot_d1
    .DD msg_boot_d2
    .DD msg_boot_d3
class_table:
    .DD msg_none
    .DD msg_storage
    .DD msg_input
    .DD msg_timer
    .DD msg_rtc
    .DD msg_video
    .DD msg_unknown

beep_post_ok:
    .dw 22, 80, 0, 0
beep_err_read:
    .dw 22, 80, 80, 22, 80, 80, 22, 80, 0, 0
beep_err_noboot:
    .dw 22, 400, 150, 22, 400, 150, 22, 400, 0, 0
beep_err_timeout:
    .dw 22, 500, 0, 0
beep_err_pw:
    .dw 22, 80, 80, 22, 80, 80, 22, 80, 0, 0
beep_err_cmos:
    .dw 22, 80, 80, 22, 80, 0, 0

LOGO_TW: .db 16
LOGO_TH: .db 6
LOGO_NGLYPH: .db 76
logo_code_table:
    .db 0x80
    .db 0x81
    .db 0x82
    .db 0x83
    .db 0x84
    .db 0x85
    .db 0x86
    .db 0x87
    .db 0x88
    .db 0x89
    .db 0x8A
    .db 0x8B
    .db 0x8C
    .db 0x8D
    .db 0x8E
    .db 0x8F
    .db 0x90
    .db 0x91
    .db 0x92
    .db 0x93
    .db 0x94
    .db 0x95
    .db 0x96
    .db 0x97
    .db 0x98
    .db 0x99
    .db 0x9A
    .db 0x9B
    .db 0x9C
    .db 0x9D
    .db 0x9E
    .db 0x9F
    .db 0xA0
    .db 0xA1
    .db 0xA2
    .db 0xA3
    .db 0xA4
    .db 0xA5
    .db 0xA6
    .db 0xA7
    .db 0xA8
    .db 0xA9
    .db 0xAA
    .db 0xAB
    .db 0xAC
    .db 0xAD
    .db 0xAE
    .db 0xAF
    .db 0xB0
    .db 0xB1
    .db 0xB2
    .db 0xB3
    .db 0xB4
    .db 0xB5
    .db 0xB6
    .db 0xB7
    .db 0xB8
    .db 0xBD
    .db 0xBE
    .db 0xBF
    .db 0xC0
    .db 0xC1
    .db 0xC2
    .db 0xC3
    .db 0xC4
    .db 0xC5
    .db 0xC6
    .db 0xC7
    .db 0xCA
    .db 0xCB
    .db 0xCE
    .db 0xCF
    .db 0xD0
    .db 0xD1
    .db 0xD2
    .db 0xD3
logo_cell_table:
    .dw 0x8009, 0x8109, 0x8209, 0x8309, 0x8409, 0x8509, 0x8609, 0x8709
    .dw 0x8809, 0x8909, 0x8109, 0x8509, 0x8A09, 0x8B09, 0x8509, 0x8C09
    .dw 0x8D09, 0x8E09, 0x8F09, 0x9009, 0x9190, 0x9290, 0x9309, 0x9409
    .dw 0x9509, 0x9609, 0x9709, 0x9809, 0x9909, 0x9A90, 0x9B09, 0x9C09
    .dw 0x9D09, 0x9E09, 0x9F09, 0xA009, 0xA190, 0xA290, 0xA309, 0xA409
    .dw 0xA509, 0xA609, 0xA790, 0xA809, 0xA909, 0xAA90, 0xAB90, 0xAC09
    .dw 0xAD09, 0xAE09, 0xAF09, 0xB009, 0xB109, 0xB209, 0xB309, 0xB409
    .dw 0xB509, 0xB309, 0xB609, 0xB709, 0xB809, 0xBD09, 0xB709, 0xBE09
    .dw 0xBF09, 0xC009, 0xC109, 0xC209, 0xC309, 0xC409, 0xC509, 0xC609
    .dw 0xC709, 0xCA09, 0xCB09, 0xCE09, 0xCF09, 0xD009, 0xD109, 0xD209
    .dw 0xD300, 0xD300, 0xD300, 0xD300, 0xD300, 0xD300, 0xD300, 0xD300
    .dw 0xD300, 0xD300, 0xD300, 0xD300, 0xD300, 0xD300, 0xD300, 0xD300
logo_glyph_data:
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0x01, 0x00, 0x07
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x7F, 0x7F, 0xFF, 0xFF, 0xFF, 0x00, 0xFF
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFC, 0xFE, 0xFE, 0xFF, 0xFF, 0x00, 0xFF
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0x07, 0x07, 0x07, 0x07, 0x00, 0xC7
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0xFF
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFE, 0xFE, 0xFF, 0xFF, 0xFF, 0x00, 0xFF
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xC0
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3F, 0x7F, 0x7F, 0x7F, 0x7F, 0x00, 0x3F
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFE, 0xFE, 0xFE, 0xFE, 0xFE, 0x00, 0xFE
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80, 0x80, 0x80, 0x00, 0xC3
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3F, 0x7F, 0x7F, 0xFF, 0xFF, 0x00, 0xFF
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x80, 0x80, 0x00, 0xE0
    .db 0x07, 0x07, 0x07, 0x03, 0x07, 0x07, 0x07, 0x07, 0x07, 0x00, 0x07, 0x07, 0x07, 0x07, 0x07, 0x00
    .db 0xFF, 0xF8, 0xF8, 0xF0, 0xC0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00
    .db 0xFF, 0x3F, 0x1F, 0x1F, 0x07, 0x07, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0xC7, 0xC7, 0xC7, 0xC3, 0xC3, 0xC7, 0x87, 0x07, 0x07, 0x00, 0x03, 0x07, 0x07, 0x07, 0x07, 0x00
    .db 0x00, 0x0F, 0x1F, 0x3F, 0x1F, 0x1F, 0x1F, 0x1F, 0x1F, 0xFF, 0x0F, 0x00, 0x00, 0x00, 0x00, 0xFF
    .db 0x00, 0xC0, 0xE0, 0xE0, 0xF8, 0xF8, 0xF8, 0xF8, 0xF0, 0xFF, 0xC0, 0x00, 0x00, 0x00, 0x00, 0xFF
    .db 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0x00, 0xC0, 0xC0, 0xC0, 0x80, 0x00, 0x00
    .db 0x3F, 0x07, 0x07, 0x03, 0x07, 0x07, 0x07, 0x07, 0x07, 0x00, 0x07, 0x07, 0x07, 0x07, 0x07, 0x00
    .db 0xFC, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00
    .db 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x00, 0x03, 0x03, 0x03, 0x03, 0x03, 0x00
    .db 0xFF, 0xFC, 0xFC, 0xF8, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00
    .db 0xFF, 0x1F, 0x1F, 0x0F, 0x03, 0x07, 0x07, 0x07, 0x07, 0x00, 0x07, 0x07, 0x07, 0x07, 0x07, 0x00
    .db 0xE3, 0xE3, 0xE3, 0xC1, 0xC3, 0xE3, 0xE3, 0xE3, 0xE3, 0x00, 0xC3, 0xE3, 0xE3, 0xE0, 0xE0, 0x00
    .db 0x00, 0x03, 0x03, 0x07, 0x1F, 0x1F, 0x1F, 0x0F, 0x07, 0xFF, 0x01, 0x00, 0x00, 0x00, 0x00, 0xFF
    .db 0xFF, 0x1F, 0x1F, 0x0F, 0x03, 0x03, 0x01, 0x00, 0x00, 0x00, 0x00, 0xFE, 0xFE, 0xFF, 0xFF, 0x00
    .db 0xE0, 0xE0, 0xE0, 0xC0, 0xE0, 0xE0, 0xE0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x07, 0x07, 0x07, 0x07, 0x07, 0x00, 0x07, 0x07, 0x07, 0x07, 0x07, 0x03, 0x07, 0x07, 0x07, 0x01
    .db 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00, 0xE0, 0xE0, 0xE0, 0xE0, 0xC0, 0xF0, 0xF8, 0xFF, 0xFF, 0xFF
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x07, 0x07, 0x07, 0x07, 0x1F, 0x3F, 0xFF, 0xFF, 0xFF
    .db 0x07, 0x07, 0x07, 0x07, 0x03, 0x00, 0x07, 0xC7, 0xC7, 0xC7, 0xC3, 0xC3, 0xC7, 0xC7, 0xC7, 0x87
    .db 0x00, 0x00, 0x00, 0x00, 0x1F, 0xFF, 0x1F, 0x1F, 0x1F, 0x1F, 0x1F, 0x1F, 0x0F, 0x00, 0x00, 0x00
    .db 0x00, 0x00, 0x00, 0x00, 0xE0, 0xFF, 0xF8, 0xF8, 0xF8, 0xF8, 0xF8, 0xE0, 0xC0, 0x00, 0x00, 0x00
    .db 0x80, 0xC0, 0xC0, 0xC0, 0xC0, 0x00, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0xC0, 0x80
    .db 0x07, 0x07, 0x07, 0x07, 0x07, 0x00, 0x07, 0x07, 0x07, 0x07, 0x07, 0x07, 0x0F, 0x3F, 0x7F, 0x7F
    .db 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0xF0, 0xFE, 0xFE, 0xFE
    .db 0x03, 0x03, 0x03, 0x03, 0x03, 0x00, 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x01
    .db 0x1F, 0x1F, 0x1F, 0x1F, 0x1F, 0xFF, 0x1F, 0x1F, 0x1F, 0x1F, 0x1F, 0x07, 0x03, 0x00, 0x00, 0x00
    .db 0x07, 0x07, 0x07, 0x07, 0x07, 0x00, 0x07, 0x07, 0x07, 0x07, 0x03, 0x1F, 0x1F, 0xFF, 0xFF, 0xFF
    .db 0xE0, 0xE0, 0xE0, 0xE0, 0xC0, 0x00, 0xE1, 0xE3, 0xE3, 0xE3, 0xC3, 0xC1, 0xE3, 0xE3, 0xC3, 0xC0
    .db 0xC0, 0xC0, 0xC0, 0xE0, 0xFF, 0xFF, 0x3F, 0x1F, 0x1F, 0x1F, 0x1F, 0x03, 0x01, 0x00, 0x00, 0x00
    .db 0x00, 0x00, 0x00, 0x20, 0xF0, 0xFF, 0xF8, 0xF8, 0xFC, 0xF8, 0xFC, 0xF0, 0xE0, 0x00, 0x00, 0x00
    .db 0xC0, 0xE0, 0xE0, 0xE0, 0xE0, 0x00, 0xE0, 0xE0, 0xE0, 0xE0, 0xE0, 0xC0, 0xE0, 0xE0, 0xE0, 0xC0
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F, 0x00, 0x00, 0x00, 0x3F
    .db 0x00, 0xFF, 0x7F, 0x7F, 0x7F, 0x3F, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0xE7
    .db 0x00, 0xFE, 0xFE, 0xFE, 0xFC, 0xFC, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0xE7
    .db 0x00, 0x07, 0x07, 0x07, 0x07, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x3D
    .db 0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0xC0
    .db 0x00, 0xFF, 0xFE, 0xFE, 0xFE, 0xFC, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x7F, 0x7F, 0x7F, 0x7F, 0x3F, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x70
    .db 0x00, 0xFE, 0xFE, 0xFE, 0xFE, 0xFC, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0xFF, 0x7F, 0x7F, 0x7F, 0x3F, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0xFF, 0xFF, 0xFE, 0xFE, 0xFC, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x01
    .db 0x00, 0x7F, 0x7F, 0x3F, 0x3F, 0x3F, 0x00, 0x00, 0x00, 0x00, 0x00, 0xFF, 0x00, 0x00, 0x00, 0x9C
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF8, 0x00, 0x00, 0x00, 0x00
    .db 0x3F, 0x3F, 0x07, 0x07, 0x07, 0x07, 0x07, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0xEF, 0xFE, 0x1C, 0x1C, 0x1C, 0x1E, 0x0F, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0xE7, 0x73, 0x01, 0x01, 0x63, 0xF3, 0xE7, 0xEF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0xB9, 0xF9, 0xF1, 0xE1, 0xF1, 0xF9, 0xB9, 0x3D, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0xC0, 0xCD, 0xDF, 0xDF, 0xDC, 0xDC, 0xDC, 0xDC, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0xC3, 0xCF, 0xEE, 0xEE, 0xEE, 0xEF, 0xE7, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x80, 0xE0, 0xE0, 0x00, 0x60, 0xE0, 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x70, 0x77, 0x77, 0x77, 0x77, 0x77, 0x77, 0x77, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x63, 0xF7, 0xF7, 0x77, 0x77, 0x77, 0x77, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x70, 0xFB, 0xFB, 0x3B, 0x3B, 0x3B, 0x39, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0xE7, 0xFF, 0xFB, 0xBB, 0xB9, 0xF9, 0xF1, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x39, 0x3B, 0xF7, 0xF3, 0xE7, 0xE7, 0xE3, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x03, 0xE7, 0xF7, 0x3F, 0xFB, 0xBB, 0xFB, 0xFB, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x9C, 0xDC, 0xDC, 0xDD, 0x9D, 0x9D, 0xDD, 0xDC, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x78, 0xFC, 0xFE, 0xCE, 0xCE, 0xFC, 0xF8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0xDC, 0xFE, 0xFE, 0xEE, 0xEE, 0xEE, 0xEE, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
    .db 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00

; ---- BIOS RAM labels (no bytes emitted; nothing may emit after this block) ----
.org 0x00040000
boot_default_drive:
.org 0x00040004
setup_screen_w:
.org 0x00040008
setup_screen_h:
.org 0x0004000C
setup_frame_w:
.org 0x00040010
setup_frame_h:
.org 0x00040014
setup_inner_w:
.org 0x00040018
setup_help_y:
.org 0x0004001C
setup_title_x:
.org 0x00040020
cmos_was_bad:
.org 0x00040024
row_dim:
.org 0x0004002C
disk_status:
.org 0x00040034
psg_enabled:
.org 0x00040038
logo_active:
.org 0x0004003C
logo_vram:
.org 0x00040040
logo_stride:
.org 0x00040044
logo_enabled:
.org 0x00040048
setup_tab:
.org 0x00040080
cmos_temp:                      ; 48 bytes: 0x40080..0x400AF
.org 0x000400A0
cmos_params:
.org 0x000400A4
cmos_video:
.org 0x000400A8
cmos_bootdrv:
.org 0x000400AC
cmos_sum:
.org 0x000400C0
pw_buf1:
.org 0x000400E0
pw_buf2:
.org 0x00040100
bm_scratch:                     ; 1024 bytes
.org 0x00040500
bm_stat:                        ; 4 dword: 0 empty / 1 present / 2 bootable
.org 0x00040510
bm_sig:                         ; 4 dword: signature bytes 4-7
.org 0x00048000
logo_backup:                    ; 76 * 16 = 1216 байт