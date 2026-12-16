; ===========================
; CBIOS v0.3.3 - Cawa's BIOS
; ===========================

.org 0x000000
.text

preinit:
    CLI
    JMP init
    NOP

biosman: .dd 0x000CB105
biosver: .dd 0x00030003
biosstr: .db "CBIOS v0.3.3", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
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

    CALL build_dlt
    CALL draw_device_table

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
    XOR A0, A0
    LDI.DW EX2, 0x00000000
    LDI.DW EX3, 0x00000001
    LOD.DW A1, [0x00030104]
    CALLR A1
    LOD.DW EX1, [disk_status]
    CMP EX1, R0
    JMP.E boot_read_ok
    LDI.DW EX6, 0xFFFFFFFF
    CMP EX1, EX6
    JMP.E disk_timeout_error
    JMP disk_read_error

boot_read_ok:
    LDI.DW EX7, 2000
    STR.DW EX7, [0x00020031]
cbios_delay:
    LOD.DW EX7, [0x00020031]
    CMP.DW EX7, 1000
    JMP.GR cbios_delay

    LDI.B XL1, 0x05             ; scroll off
    STR.B XL1, [0x00020019]
    LDI.B XL1, 0x03             ; cursor off
    STR.B XL1, [0x00020019]
    STR.B R0, [0x0002001A]      ; VC_MODE = 0
    LDI.B XL1, 0x07
    STR.B XL1, [0x0002001B]     ; TERM_ATTR = 0x07
    LDI.B XL1, 0x01             ; clear
    STR.B XL1, [0x00020019]
    JMA 0x00060008

disk_read_error:
    LDI.B XL1, 0x0A
    STR.B XL1, [0x00020018]
    LDI.DW IX, msg_disk_error
    CALL print_string_nt
    HALT

disk_timeout_error:
    LDI.B XL1, 0x0A
    STR.B XL1, [0x00020018]
    LDI.DW IX, msg_timeout
    CALL print_string_nt
    HALT

disk_not_found_error:
    LDI.B XL1, 0x0A
    STR.B XL1, [0x00020018]
    LDI.DW IX, msg_no_disk
    CALL print_string_nt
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
    STR.DW EX7, [0x00020116]
    LOD.DW EX2, [0x00020100]
    LDI.DW EX5, 0x000000FF
    AND EX2, EX5
    CMP.B XL2, 0x01
    JMP.NE fbd_scan
    LOD.DW EX2, [0x00020110]
    CMP.B XL2, 0x00
    JMP.NE fbd_scan
    CALL check_bootable
    CMP EX1, R0
    JMP.NE fbd_found
fbd_scan:
    LDI.DW EX6, 4
    XOR EX7, EX7
fbd_loop:
    STR.DW EX7, [0x00020116]
    LOD.DW EX2, [0x00020100]
    LDI.DW EX5, 0x000000FF
    AND EX2, EX5
    CMP.B XL2, 0x01
    JMP.NE fbd_next
    LOD.DW EX2, [0x00020110]
    CMP.B XL2, 0x00
    JMP.NE fbd_next
    CALL check_bootable
    CMP EX1, R0
    JMP.NE fbd_found
fbd_next:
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
    XOR EX7, EX7
    XOR EX4, EX4
    LOD.DW EX7, [0x0002000C]
    LSR EX7, 10
    COPY EX3, EX7
memtest_hex2dec:
    XOR FL, FL
    INC XL4
    COPY EX2, EX3
    DIV.DW EX3, 10
    REM.DW EX2, 10
    COPY EX1, EX2
    ADD.B XL1, 0x30
    PUSH XL1
    CMP.DW EX3, 0x00000000
    JMP.NZ memtest_hex2dec
memtest_decout:
    DEC XL4
    POP XL1
    STR.B XL1, [0x00020018]
    JMP.NZ memtest_decout
    COPY EX4, R0
    COPY EX3, R0
    COPY EX2, R0
    COPY EX1, R0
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
    JMP.E read_disk_ready
    DEC EX6
    CMP.DW EX6, 0x00000000
    JMP.NE read_disk_wait_ready
    LDI.DW EX1, 0xFFFFFFFF
    STR.DW EX1, [disk_status]
    JMP read_disk_done

read_disk_ready:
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
    JMP.E write_disk_ready
    DEC EX6
    CMP.DW EX6, 0x00000000
    JMP.NE write_disk_wait_ready
    LDI.DW EX1, 0xFFFFFFFF
    STR.DW EX1, [disk_status]
    JMP write_disk_done

write_disk_ready:
    LDI.B XL7, 1
    STR.DW EX7, [0x00020111]
    XOR EX7, EX7
    STR.DW EX7, [0x00020111]

    ADD IX, A0
    XOR A0, A0
    INC EX2
    DEC EX3
    JMP.NZ write_disk_loop_sectors

    STR.DW R0, [disk_status]
    STR.DW R0, [0x0002011C]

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

cmos_load:                      ; CMOS -> temp, refresh runtime boot drive
    PUSH EX1
    PUSH EX2
    PUSH IX
    PUSH IY
    PUSH A0
    LDI.DW IX, 0x00010C00
    LDI.DW IY, cmos_temp
    LDI.DW A0, 44
    CALL copy_block
    LOD.DW EX1, [cmos_bootdrv]
    LDI.DW EX2, 4
    CMP EX1, EX2
    JMP.LS cmos_load_ok
    LDI.DW EX2, 0xFFFFFFFF
    CMP EX1, EX2
    JMP.E cmos_load_ok
    LDI.DW EX1, 0xFFFFFFFF
cmos_load_ok:
    STR.DW EX1, [boot_default_drive]
    POP A0
    POP IY
    POP IX
    POP EX2
    POP EX1
    RET

cmos_save:                      ; temp -> CMOS
    PUSH IX
    PUSH IY
    PUSH A0
    LDI.DW IX, cmos_temp
    LDI.DW IY, 0x00010C00
    LDI.DW A0, 44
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
    LOD.DW EX2, [IX+EX1]        ; DEV_DATA of slot
    COPY EX1, A7
    LSL EX1, 2
    STR.DW EX2, [IY+EX1]        ; DLT[slot]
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
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    COPY EX1, EX6
    LSR EX1, 8
    LDI.DW EX5, 0xFF
    AND EX1, EX5
    CALL print_byte_hex
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    COPY EX1, EX6
    LSR EX1, 16
    LDI.DW EX5, 0xFF
    AND EX1, EX5
    CALL print_byte_hex
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    COPY EX1, EX6
    LDI.DW EX5, 0xFF
    AND EX1, EX5
    CALL print_byte_hex
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    COPY EX1, EX6
    LDI.DW EX5, 0xFF
    AND EX1, EX5
    CMP EX1, R0
    JMP.EQ ddt_no_drive
    COPY EX1, EX6
    LSR EX1, 8
    LDI.DW EX5, 0xFF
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

; -----------------------------------------------------------------------------
; BIOS SETUP MENU
; -----------------------------------------------------------------------------
setup_calc_layout:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    LOD.DW EX1, [0x00020060]
    LOD.DW EX2, [0x00020064]
    STR.DW EX1, [setup_screen_w]
    STR.DW EX2, [setup_screen_h]
    COPY EX3, EX1
    LDI.DW EX1, 2
    SUB EX3, EX1
    STR.DW EX3, [setup_frame_w]
    LOD.DW EX3, [setup_screen_w]
    LDI.DW EX1, 4
    SUB EX3, EX1
    STR.DW EX3, [setup_inner_w]
    LOD.DW EX3, [setup_screen_h]
    LDI.DW EX1, 2
    SUB EX3, EX1
    STR.DW EX3, [setup_frame_h]
    LOD.DW EX3, [setup_screen_h]
    LDI.DW EX1, 3
    SUB EX3, EX1
    STR.DW EX3, [setup_help_y]
    LOD.DW EX3, [setup_screen_h]
    LDI.DW EX1, 8
    SUB EX3, EX1
    STR.DW EX3, [setup_panel_h]
    LOD.DW EX3, [setup_screen_h]
    LDI.DW EX1, 10
    SUB EX3, EX1
    STR.DW EX3, [setup_panel_fill_h]
    LOD.DW EX3, [setup_screen_h]
    LDI.DW EX1, 12
    SUB EX3, EX1
    STR.DW EX3, [setup_desc_h]
    LOD.DW EX3, [setup_screen_w]
    LDI.DW EX1, 21
    SUB EX3, EX1
    LSR EX3, 1
    STR.DW EX3, [setup_title_x]
    LOD.DW EX3, [setup_screen_w]
    LDI.DW EX1, 78
    CMP EX3, EX1
    JMP.GE scl_wide
    XOR EX3, EX3
    STR.DW EX3, [setup_right_panel]
    JMP scl_done
scl_wide:
    LDI.DW EX3, 1
    STR.DW EX3, [setup_right_panel]
scl_done:
    POP EX3
    POP EX2
    POP EX1
    RET

setup_enter:
    CALL cmos_load
    JMP setup_menu

setup_menu:
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    CALL setup_calc_layout
    LDI.DW EX1, 1
    LDI.DW EX2, 1
    LOD.DW EX3, [setup_frame_w]
    LOD.DW EX4, [setup_frame_h]
    CALL draw_box
    LDI.B XL2, 0x9F
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 2
    LDI.DW EX2, 2
    LOD.DW EX3, [setup_inner_w]
    LDI.DW EX4, 1
    CALL fill_rect
    LOD.DW EX1, [setup_title_x]
    LDI.DW EX2, 2
    LDI.DW IX, msg_setup_title
    CALL print_at
    LDI.DW EX1, 3
    LDI.DW EX2, 4
    LDI.DW EX3, 26
    LOD.DW EX4, [setup_panel_h]
    CALL draw_box
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 4
    LDI.DW EX2, 5
    LDI.DW EX3, 24
    LOD.DW EX4, [setup_panel_fill_h]
    CALL fill_rect
    LOD.DW EX7, [setup_right_panel]
    CMP EX7, R0
    JMP.E setup_menu_no_right
    LDI.DW EX1, 32
    LDI.DW EX2, 4
    LDI.DW EX3, 44
    LOD.DW EX4, [setup_panel_h]
    CALL draw_box
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 33
    LDI.DW EX2, 5
    LDI.DW EX3, 42
    LOD.DW EX4, [setup_panel_fill_h]
    CALL fill_rect
    LDI.DW EX1, 34
    LDI.DW EX2, 5
    LDI.DW IX, msg_setup_desc
    CALL print_at
setup_menu_no_right:
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 2
    LOD.DW EX2, [setup_help_y]
    LOD.DW EX3, [setup_inner_w]
    LDI.DW EX4, 1
    CALL fill_rect
    LDI.DW EX1, 3
    LOD.DW EX2, [setup_help_y]
    LDI.DW IX, msg_setup_help
    CALL print_at
    XOR EX5, EX5
    JMP setup_redraw

setup_redraw:
    LDI.DW EX1, 6
    LDI.DW EX2, 6
    LDI.DW IX, msg_setup_info
    CALL setup_draw_item
    LDI.DW EX1, 6
    LDI.DW EX2, 8
    LDI.DW IX, msg_setup_boot
    CALL setup_draw_item
    LDI.DW EX1, 6
    LDI.DW EX2, 10
    LDI.DW IX, msg_setup_devices
    CALL setup_draw_item
    LDI.DW EX1, 6
    LDI.DW EX2, 12
    LDI.DW IX, msg_setup_save
    CALL setup_draw_item
    LDI.DW EX1, 6
    LDI.DW EX2, 14
    LDI.DW IX, msg_setup_exit
    CALL setup_draw_item
    LOD.DW EX7, [setup_right_panel]
    CMP EX7, R0
    JMP.E setup_skip_desc
    CALL setup_draw_description
setup_skip_desc:
    JMP setup_wait_key

setup_wait_key:
    CALL wait_key
    CMP.B XL7, 0x48
    JMP.E setup_up
    CMP.B XL7, 0x50
    JMP.E setup_down
    CMP.B XL7, 0x0D
    JMP.E setup_enter_key
    CMP.B XL7, 0x1B
    JMP.E setup_exit_nosave
    JMP setup_wait_key

setup_up:
    CMP EX5, R0
    JMP.E setup_redraw
    DEC EX5
    JMP setup_redraw
setup_down:
    LDI.DW EX6, 4
    CMP EX5, EX6
    JMP.GE setup_redraw
    INC EX5
    JMP setup_redraw

setup_enter_key:
    CMP EX5, R0
    JMP.E setup_show_info
    LDI.DW EX6, 1
    CMP EX5, EX6
    JMP.E setup_show_boot
    LDI.DW EX6, 2
    CMP EX5, EX6
    JMP.E setup_show_devices
    LDI.DW EX6, 3
    CMP EX5, EX6
    JMP.E setup_exit_save
    LDI.DW EX6, 4
    CMP EX5, EX6
    JMP.E setup_exit_nosave
    JMP setup_redraw

setup_exit_save:
    CALL cmos_save
    JMP setup_exit_nosave

setup_exit_nosave:
    LDI.B XL2, 0x07
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    JMP init

setup_show_info:
    CALL setup_info_screen
    JMP setup_menu
setup_show_boot:
    CALL setup_boot_screen
    JMP setup_menu
setup_show_devices:
    CALL setup_devices_screen
    JMP setup_menu

setup_draw_item:
    PUSH EX1
    PUSH EX2
    PUSH EX6
    PUSH IX
    COPY EX6, EX2
    LDI.DW EX7, 6
    SUB EX6, EX7
    LSR EX6, 1
    PUSH EX2
    CMP EX6, EX5
    JMP.NE sdi_normal
    LDI.B XL2, 0x7F
    JMP sdi_attr_set
sdi_normal:
    LDI.B XL2, 0x70
sdi_attr_set:
    STR.B XL2, [0x0002001B]
    POP EX2
    CALL gotoxy
    LDI.B XL1, 0x20
    CMP EX6, EX5
    JMP.NE sdi_not_sel
    LDI.B XL1, 0x3E
sdi_not_sel:
    STR.B XL1, [0x00020018]
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    CALL print_string_nt
    POP IX
    POP EX6
    POP EX2
    POP EX1
    RET

setup_draw_description:
    PUSH EX1
    PUSH EX2
    PUSH EX5
    PUSH IX
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 34
    LDI.DW EX2, 7
    LDI.DW EX3, 40
    LOD.DW EX4, [setup_desc_h]
    CALL fill_rect
    LDI.DW EX1, 34
    LDI.DW EX2, 7
    CMP EX5, R0
    JMP.NE sdd_not0
    LDI.DW IX, msg_desc_info
    JMP sdd_print
sdd_not0:
    LDI.DW EX6, 1
    CMP EX5, EX6
    JMP.NE sdd_not1
    LDI.DW IX, msg_desc_boot
    JMP sdd_print
sdd_not1:
    LDI.DW EX6, 2
    CMP EX5, EX6
    JMP.NE sdd_not2
    LDI.DW IX, msg_desc_devices
    JMP sdd_print
sdd_not2:
    LDI.DW EX6, 3
    CMP EX5, EX6
    JMP.NE sdd_not3
    LDI.DW IX, msg_desc_save
    JMP sdd_print
sdd_not3:
    LDI.DW IX, msg_desc_exit
sdd_print:
    CALL print_at
    POP IX
    POP EX5
    POP EX2
    POP EX1
    RET

wait_key:
    LOD.B EX7, [0x0002000B]
    CMP.B XL7, 0
    JMP.E wait_key
    RET

setup_info_screen:
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    LDI.DW EX1, 10
    LDI.DW EX2, 5
    LDI.DW EX3, 60
    LDI.DW EX4, 16
    CALL draw_box
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 11
    LDI.DW EX2, 6
    LDI.DW EX3, 58
    LDI.DW EX4, 14
    CALL fill_rect
    LDI.DW EX1, 31
    LDI.DW EX2, 6
    LDI.DW IX, msg_info_title
    CALL print_at
    LDI.DW EX1, 14
    LDI.DW EX2, 9
    LDI.DW IX, msg_info_line1
    CALL print_at
    LDI.DW EX1, 14
    LDI.DW EX2, 11
    LDI.DW IX, msg_info_line2
    CALL print_at
    LDI.DW EX1, 26
    LDI.DW EX2, 18
    LDI.DW IX, msg_press_any_key
    CALL print_at
    CALL wait_key
    RET

; -----------------------------------------------------------------------------
; SETUP: Boot Options
; -----------------------------------------------------------------------------
setup_boot_screen:
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    LDI.DW EX1, 15
    LDI.DW EX2, 5
    LDI.DW EX3, 50
    LDI.DW EX4, 16
    CALL draw_box
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 16
    LDI.DW EX2, 6
    LDI.DW EX3, 48
    LDI.DW EX4, 14
    CALL fill_rect
    LDI.DW EX1, 32
    LDI.DW EX2, 6
    LDI.DW IX, msg_boot_opt_title
    CALL print_at
    LDI.DW EX1, 20
    LDI.DW EX2, 8
    LDI.DW IX, msg_boot_select
    CALL print_at
    LOD.DW EX6, [cmos_bootdrv]
    LDI.DW EX7, 4
    CMP EX6, EX7
    JMP.GE boot_screen_sel0
    CMP.B XL6, 0xFF
    JMP.E boot_screen_sel0
    COPY EX5, EX6
    JMP boot_screen_redraw
boot_screen_sel0:
    XOR EX5, EX5

boot_screen_redraw:
    XOR EX4, EX4
boot_screen_item_loop:
    COPY EX2, EX4
    LDI.DW EX7, 10
    ADD EX2, EX7
    LDI.DW EX1, 20
    CALL gotoxy
    CMP EX4, EX5
    JMP.NE bs_not_sel
    LDI.B XL2, 0x7F
    JMP bs_attr_set
bs_not_sel:
    LDI.B XL2, 0x70
bs_attr_set:
    STR.B XL2, [0x0002001B]
    CMP EX4, EX5
    JMP.NE bs_no_marker
    LDI.B XL1, 0x3E
    JMP bs_marker_done
bs_no_marker:
    LDI.B XL1, 0x20
bs_marker_done:
    STR.B XL1, [0x00020018]
    PUSH EX4
    LSL EX4, 2
    LDI.DW EX7, boot_item_table
    ADD EX7, EX4
    LOD.DW IX, [EX7]
    POP EX4
    CALL print_string_nt
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
    STR.B XL1, [0x00020018]
    COPY EX7, EX4
    STR.DW EX7, [0x00020116]
    LOD.DW EX6, [0x00020100]
    LDI.DW EX7, 0x000000FF
    AND EX6, EX7
    CMP.B XL6, 0x01
    JMP.NE bs_status_empty
    LDI.DW IX, msg_present
    JMP bs_status_print
bs_status_empty:
    LDI.DW IX, msg_empty
bs_status_print:
    CALL print_string_nt
    INC EX4
    LDI.DW EX7, 4
    CMP EX4, EX7
    JMP.NE boot_screen_item_loop

    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 18
    LDI.DW EX2, 15
    LOD.DW EX6, [cmos_params]
    LDI.DW EX7, 0x00000030
    AND EX6, EX7
    CMP EX6, EX7
    JMP.E bs_sig_off
    LDI.DW IX, msg_sig_on
    JMP bs_sig_print
bs_sig_off:
    LDI.DW IX, msg_sig_off
bs_sig_print:
    CALL print_at

    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 16
    LDI.DW EX2, 18
    LDI.DW EX3, 48
    LDI.DW EX4, 1
    CALL fill_rect
    LDI.DW EX1, 18
    LDI.DW EX2, 18
    LDI.DW IX, msg_boot_set_help
    CALL print_at

boot_screen_wait:
    CALL wait_key
    CMP.B XL7, 0x48
    JMP.E bs_up
    CMP.B XL7, 0x50
    JMP.E bs_down
    CMP.B XL7, 0x0D
    JMP.E bs_set
    CMP.B XL7, 0x42             ; 'B'
    JMP.E bs_toggle
    CMP.B XL7, 0x62             ; 'b'
    JMP.E bs_toggle
    CMP.B XL7, 0x1B
    JMP.E bs_exit
    JMP boot_screen_wait

bs_up:
    CMP EX5, R0
    JMP.E boot_screen_redraw
    DEC EX5
    JMP boot_screen_redraw
bs_down:
    LDI.DW EX6, 3
    CMP EX5, EX6
    JMP.GE boot_screen_redraw
    INC EX5
    JMP boot_screen_redraw

bs_toggle:
    LOD.DW EX6, [cmos_params]
    LDI.DW EX7, 0x00000030
    XOR EX6, EX7
    STR.DW EX6, [cmos_params]
    JMP boot_screen_redraw

bs_set:
    COPY EX7, EX5
    STR.DW EX7, [0x00020116]
    LOD.DW EX6, [0x00020100]
    LDI.DW EX7, 0x000000FF
    AND EX6, EX7
    CMP.B XL6, 0x01
    JMP.NE bs_no_media
    STR.DW EX5, [cmos_bootdrv]  ; temp only; flushed on Save & Exit
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 16
    LDI.DW EX2, 18
    LDI.DW EX3, 48
    LDI.DW EX4, 1
    CALL fill_rect
    LDI.DW EX1, 19
    LDI.DW EX2, 18
    LDI.DW IX, msg_boot_set_ok
    CALL print_at
    CALL wait_key
    JMP bs_exit

bs_no_media:
    LDI.B XL2, 0x70
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 16
    LDI.DW EX2, 18
    LDI.DW EX3, 48
    LDI.DW EX4, 1
    CALL fill_rect
    LDI.B XL2, 0x7C
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 17
    LDI.DW EX2, 18
    LDI.DW IX, msg_boot_no_media
    CALL print_at
    CALL wait_key
    JMP boot_screen_redraw

bs_exit:
    LDI.B XL2, 0x07
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    RET

setup_devices_screen:
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    CALL draw_device_table
    LDI.DW EX1, 0
    LDI.DW EX2, 18
    LDI.DW IX, msg_press_any_key
    CALL print_at
    CALL wait_key
    RET

; -----------------------------------------------------------------------------
; BOOT MENU
; -----------------------------------------------------------------------------
boot_menu_redraw:
    PUSH EX1
    PUSH EX2
    PUSH EX3
    PUSH EX4
    PUSH EX5
    PUSH EX6
    PUSH EX7
    PUSH IX
    PUSH A0
    XOR EX4, EX4
bmr_item_loop:
    COPY EX2, EX4
    LDI.DW EX7, 8
    ADD EX2, EX7
    LDI.DW EX1, 16
    CALL gotoxy
    COPY EX7, EX4
    STR.DW EX7, [0x00020116]
    LOD.DW EX6, [0x00020100]
    LDI.DW EX7, 0x000000FF
    AND EX6, EX7
    CMP EX4, EX5
    JMP.NE bmr_not_selected
    LDI.B XL2, 0x70
    JMP bmr_attr_set
bmr_not_selected:
    CMP.B XL6, 0x01
    JMP.NE bmr_empty
    LDI.B XL2, 0x1F
    JMP bmr_attr_set
bmr_empty:
    LDI.B XL2, 0x17
bmr_attr_set:
    STR.B XL2, [0x0002001B]
    CMP EX4, EX5
    JMP.NE bmr_no_marker
    LDI.B XL1, '>'
    STR.B XL1, [0x00020018]
    JMP bmr_print_text
bmr_no_marker:
    LDI.B XL1, 0x20
    STR.B XL1, [0x00020018]
bmr_print_text:
    PUSH EX4
    LSL EX4, 2
    LDI.DW EX7, boot_item_table
    ADD EX7, EX4
    LOD.DW IX, [EX7]
    POP EX4
    CALL print_string_nt
    INC EX4
    LDI.DW EX7, 4
    CMP EX4, EX7
    JMP.NE bmr_item_loop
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

boot_menu:
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    LDI.DW EX1, 15
    LDI.DW EX2, 5
    LDI.DW EX3, 50
    LDI.DW EX4, 16
    CALL draw_box
    LDI.DW EX1, 17
    LDI.DW EX2, 6
    CALL gotoxy
    LDI.DW IX, msg_boot_title
    CALL print_string_nt
    LDI.DW EX1, 15
    LDI.DW EX2, 7
    LDI.DW EX3, 50
    CALL draw_table_sep
    XOR EX5, EX5
bm_redraw:
    CALL boot_menu_redraw
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 15
    LDI.DW EX2, 12
    LDI.DW EX3, 50
    CALL draw_table_sep
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 17
    LDI.DW EX2, 13
    LDI.DW IX, msg_boot_help1
    CALL print_at
    LDI.DW EX1, 17
    LDI.DW EX2, 14
    LDI.DW IX, msg_boot_help2
    CALL print_at
    LDI.DW EX1, 17
    LDI.DW EX2, 15
    LDI.DW IX, msg_boot_help3
    CALL print_at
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
    JMP.E bm_redraw
    DEC EX5
    JMP bm_redraw
bm_down:
    LDI.DW EX6, 3
    CMP EX5, EX6
    JMP.GE bm_redraw
    INC EX5
    JMP bm_redraw
bm_default:
    LDI.B XL2, 0x07
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    XOR EX1, EX1
    RET
bm_select:
    COPY EX7, EX5
    STR.DW EX7, [0x00020116]
    LOD.DW EX6, [0x00020100]
    LDI.DW EX7, 0x000000FF
    AND EX6, EX7
    CMP.B XL6, 0x01
    JMP.NE bm_empty_drive
    CALL check_bootable
    CMP EX1, R0
    JMP.E bm_empty_drive
    LDI.B XL2, 0x07
    STR.B XL2, [0x0002001B]
    CALL clear_screen
    LDI.DW EX1, 1
    RET
bm_empty_drive:
    LDI.B XL2, 0x1C
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 17
    LDI.DW EX2, 18
    LDI.DW IX, msg_boot_empty
    CALL print_at
    CALL wait_key
    LDI.B XL2, 0x1F
    STR.B XL2, [0x0002001B]
    LDI.DW EX1, 16
    LDI.DW EX2, 18
    CALL gotoxy
    LDI.DW EX3, 48
    LDI.B XL1, 0x20
bm_clear_err:
    STR.B XL1, [0x00020018]
    DEC EX3
    JMP.NZ bm_clear_err
    JMP bm_redraw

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

msg_init:             .db "Init CBIOS v0.3.3", 0
msg_ram:              .db "RAM:", 0
msg_kb:               .db "KB", 0
msg_loading:          .db "Starting system disk . . .", 0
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
msg_setup_title:      .db " CBIOS SETUP UTILITY ", 0
msg_setup_info:       .db "System Information", 0
msg_setup_boot:       .db "Boot Options", 0
msg_setup_devices:    .db "Devices", 0
msg_setup_save:       .db "Save & Exit", 0
msg_setup_exit:       .db "Exit Without Saving", 0
msg_setup_help:       .db "Up/Down = select, Enter = open, Esc = exit", 0
msg_setup_desc:       .db "Description:", 0
msg_desc_info:        .db "View CPU and BIOS version information.", 0
msg_desc_boot:        .db "Configure boot device order and options.", 0
msg_desc_devices:     .db "View installed system devices.", 0
msg_desc_save:        .db "Save changes and exit setup.", 0
msg_desc_exit:        .db "Discard changes and exit setup.", 0
msg_info_title:       .db "System Information", 0
msg_info_line1:       .db "CPU: i80148", 0
msg_info_line2:       .db "BIOS: CBIOS v0.3.3", 0
msg_press_any_key:    .db "Press any key...", 0
msg_disk_error:       .db "Disk read error!", 0
msg_timeout:          .db "Disk timeout error!", 0
msg_no_disk:          .db "No bootable disk found!", 0
msg_boot_title:       .db "Please select boot device:", 0
msg_boot_help1:       .db "UP and DOWN to move selection", 0
msg_boot_help2:       .db "ENTER to select boot device", 0
msg_boot_help3:       .db "ESC to boot using defaults", 0
msg_boot_empty:       .db "No bootable media in selected drive!", 0
msg_boot_opt_title:   .db "Boot Options", 0
msg_boot_select:      .db "Select default boot device:", 0
msg_present:          .db "present", 0
msg_empty:            .db "empty", 0
msg_boot_set_help:    .db "Enter=set  B=check  Esc=cancel", 0
msg_boot_set_ok:      .db "Default boot device set", 0
msg_boot_no_media:    .db "No media in selected drive!", 0
msg_sig_on:           .db "Disk signature check: ON ", 0
msg_sig_off:          .db "Disk signature check: OFF", 0
msg_boot_d0:          .db "Disk 0", 0
msg_boot_d1:          .db "Disk 1", 0
msg_boot_d2:          .db "Disk 2", 0
msg_boot_d3:          .db "Disk 3", 0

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
setup_panel_h:
.org 0x00040020
setup_panel_fill_h:
.org 0x00040024
setup_desc_h:
.org 0x00040028
setup_title_x:
.org 0x0004002C
setup_right_panel:
.org 0x00040080
cmos_temp:                      ; 44 bytes: 0x40080..0x400AB
.org 0x000400A0
cmos_params:                    ; temp +0x20: params bitmap (0x30 = bypass)
.org 0x000400A4
cmos_video:                     ; temp +0x24: video mode
.org 0x000400A8
cmos_bootdrv:                   ; temp +0x28: default boot drive
.org 0x00040030
disk_status:                    ; 0 = OK, 0xFFFFFFFF = timeout/error