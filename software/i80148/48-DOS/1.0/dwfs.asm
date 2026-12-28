	; -= Error codes =-
	; 000 (0x00) - no errors
	; 001 (0x01) - file not found
	; 002 (0x02) - no access/operation canceled
	; 003 (0x03) - the disk is full
	; 004 (0x04) - mounting error
	; 005 (0x05) - formating error
	; 006 (0x06) - disk timed out
	; 007 (0x07) - bad sector
	; 008 (0x08) - cache ptr out of bounds
	; 009 (0x09) - this file already exist
	; 010 (0x0A) - directory is full
	; 011 (0x0B) - file name is too long
	; 012 (0x0C) - file extenstion is too long
	; 013 (0x0D) - out of bounds
	; 014 (0x0E) - directory not found
	; 015 (0x0F) - this directory contains files
	; 016 (0x10) - the chain is damaged

	; -= Parameters =-
	; 1. Sector size = 1024b
	; 2. Cluster size = 4096b (4 lba)
	; 3. Fat size = disk_size >> 12 

	; -= Attributes =-
	; 0x01 - read only
	; 0x02 - unremovable
	; 0x04 - hidden
	; 0x08 - reserved
	; 0x10 - directory

.ORG 0x00060000

	; bootable signature
signature: .dd 0xB007AB1E
diskfs: .dd 0x9B010000

.TEXT
goto_init:
	jmp init
	nop
	nop
	; Branch table
dwfs_free: .dd check_capacity
dwfs_flist: .dd files_list
dwfs_ldir: .dd load_dir
dwfs_mkdir: .dd create_dir
dwfs_rmdir: .dd delete_dir
dwfs_curfile: .dd current_file
dwfs_curdir: .dd current_dir
dwfs_format: .dd format_disk
dwfs_search: .dd search_file
dwfs_load: .dd load_file
dwfs_make: .dd create_file
dwfs_upd: .dd update_file
dwfs_remove: .dd delete_file
dwfs_rename: .dd rename_file
dwfs_expand: .dd expand_file
dwfs_shrink: .dd shrink_file
dwfs_stattr: .dd set_attr
dwfs_rmattr: .dd delete_attr

spec_insfile: .dd inner_search_file
spec_inmkfl: .dd inner_create_file
spec_chcache: .dd check_cache
spec_ldcache: .dd load_fat_cache
spec_flcache: .dd flush_fat_cache
spec_prname: .dd parse_name
spec_ffc: .dd find_free_cluster
spec_chkdir: .dd check_dir
spec_chload: .dd load_chain
spec_choffs: .dd chain_offset
spec_chchain: .dd check_chain

dwfs_ldroot: .dd ld_root

fat_size: .dd 0x00000000
current_fat_page: .dd 0x00000000
fs_status: .dd 0x00000000 ; #0 - FATCache_dirty, #1 - DirCache_dirty
disk_free_space: .dd 0x00000000

current_dir_ptr: .dd 0x00000000
current_record: .dd 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000
current_dirc: .dd 0x5E202020, 0x20202020, 0x20202020, 0x00000000, 0x00000001, 0x00000000, 0x00000000, 0x00000010
root_dir: .dd 0x5E202020, 0x20202020, 0x20202020, 0x00000000, 0x00000001, 0x00000000, 0x00000000, 0x00000010
current_dirc1: .dd 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x00000000
name_ext: .dd 0x00000000, 0x00000000, 0x00000000, 
name_extb: .db 0
par_dir: .db "^           ", 0
bootmgr: .db "bootmgr.bin", 0
errmsg: .db 10, "'bootmgr.bin' is missing!", 0 

stub: .db 0, 0, 0

spec_rdcl: .dd rd_cluster
spec_wrcl: .dd wr_cluster
spec_clcl: .dd clr_cluster
dwfs_entc: .dd entry_count

init:
	xor bp, bp
	ldi.dw ix, 0x00060000
	xor ex2, ex2
	copy ex3, ex2
	inc ex3
	inc ex3
	call rd_cluster
	lod.dw ex1, [0x00020118]
	add.dw ex1, 4095
	lsr ex1, 12
	str.dw ex1, [fat_size]
	xor ix, ix
	xor ex1, ex1
	call load_fat_cache
	str.dw r0, [fs_status]
	lod.dw ex2, [fat_size]
	inc ex2
	inc ex2
	str.dw ex2, [current_dir_ptr]
	xor ex3, ex3
	inc ex3
	ldi.dw ix, 0x00080000
	call rd_cluster

load_root:
	push ix
	push ex1
	ldi.dw ix, current_dirc
	lod.dw ex1, [fat_size]
	inc ex1
	inc ex1
	str.dw ex1, [ix+12]
	pop ex1
	pop ix

main:
	ldi.dw ix, bootmgr
	ldi.dw iy, 0x00082000
	xor ex1, ex1
	copy ex2, ex1
	dec ex2
	call load_file

	cmp.b xl7, 0x01
	jmp.eq bootmgr_missing
	jma 0x00082000

bootmgr_missing:
	ldi.dw xl1, 0x03
	str.b xl1, [0x00020019]
	ldi.dw xl1, 0x05
	str.b xl1, [0x00020019]
	ldi.dw xl1, 0x01
	str.b xl1, [0x00020019]
	str.b r0, [0x0002001A]
	ldi.dw ix, errmsg
	call print
	halt

	; ix - source
	; ex2 - cluster ptr
	; ex3 - cluster ctr
rd_cluster:
	push a1

	lsl ex2, 2
	lsl ex3, 2
	lod.dw a1, [0x00030104]
	callr a1
	pop a1
	ret
wr_cluster:
	push a1
	lsl ex2, 2
	lsl ex3, 2
	lod.dw a1, [0x00030108]
	callr a1
	pop a1
	ret

	; ex2 = cluster ptr
	; ex3 = cluster ctr
clr_cluster:
	lsl ex2, 2
	lsl ex3, 2
	call erase_sector
	ret
erase_sector:
	push ex4
	push ex5
	push ex6
	push ex7
	push a0
	push a1
	push a7
	xor a7, a7
	copy ex7, a7
	copy ex4, a7
	ldi.dw a1, 0x00020111
	ldi.dw ex4, 256
	xor a0, a0
erase_sector_l:
	str.dw ex2, [a1+1]
erase_sector_wrd:
	xor fl, fl
	str.dw a7, [0x0002011C]
	ldi.b xl7, 8
	str.dw r0, [0x0002011B]
	str.dw ex7, [a1]
	xor ex7, ex7
	str.dw ex7, [a1]
	add.dw a7, 4
	add.dw a0, 4
	dec ex4
	jmp.nz erase_sector_wrd
	ldi.b xl7, 4
	str.dw ex7, [a1]
	ldi.dw ex6, 0x0000FFFF
erase_sector_wait:
	lod.dw ex7, [a1-1]
	ldi.b xl5, 1
	and ex7, ex5
	cmp ex7, r0
	dec ex6
	cmp ex6, r0
	jmp.ne erase_sector_wait
	ldi.b xl7, 1
	str.dw ex7, [a1]
	xor ex7, ex7
	str.dw ex7, [a1]
	xor a0, a0
	ldi.dw ex4, 256
	inc ex2
	str.dw ex2, [a1+1]
	dec ex3
	jmp.nz erase_sector_l
erase_sector_end:
	str.dw r0, [0x0002011C]
	pop a7
	pop a1
	pop a0
	pop ex7
	pop ex6
	pop ex5
	pop ex4
	ret

	; ex1 = amount of 0xFFFFFFFF entries (chain ends)
entry_count:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push ex7
	push ex2
	push ex3
	push a0
	push ex4
	ldi.dw ex4, 0x0000FFFF
	ldi.dw ix, 0x00070000
	xor ex1, ex1
	xor ex2, ex2
	xor a0, a0
	lod.dw ex3, [fat_size]
	cmp ex3, r0
	jmp.eq entry_count_end
	lsl ex3, 10
entry_count_l:
	call check_cache
	lod.dw ex7, [ix:a0]
	cmp.dw ex7, 0xFFFFFFFF
	jmp.ne entry_count_next
	inc ex1
entry_count_next:
	inc ex2
	add.dw a0, 4
	and a0, ex4
	dec ex3
	jmp.nz entry_count_l
entry_count_end:
	pop ex4
	pop a0
	pop ex3
	pop ex2
	pop ex7
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

ld_root:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push ex1
	push ex2
	push ex3
	call check_dir
	call flush_fat_cache
	lod.dw ex2, [0x00020118]
	add.dw ex2, 4095
	lsr ex2, 12
	inc ex2
	inc ex2
	xor ex3, ex3
	inc ex3
	ldi.dw ix, 0x00080000
	call rd_cluster 
	ldi.dw ix, root_dir
	ldi.dw iy, current_dirc
	xor ex3, ex3
	ldi.dw ex2, 32
ld_root_l:
	lod.b xl1, [ix:ex3]
	str.b xl1, [iy:ex3]
	inc ex3
	dec ex2
	jmp.nz ld_root_l
	lod.dw ex2, [0x00020118]
	add.dw ex2, 4095
	lsr ex2, 12
	inc ex2
	inc ex2
	str.dw ex2, [iy+12]
ld_root_end:
	pop ex3
	pop ex2
	pop ex1
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

	; ix = source (file name ptr; which file)
	; xl1 = attribute to delete
	; ex7 = error code
delete_attr:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push ex1
	push ex2
	push a7
	push ix
	xor ex7, ex7
	call inner_search_file
	cmp.b xl7, 0x00
	jmp.ne delete_attr_end
	ldi.dw ix, 0x00080000
	lod.b xl2, [ix:a7+31]
	not xl1
	and xl2, xl1
	str.b xl2, [ix:a7+31]
	lod.dw ix, [fs_status]
	ldi.dw ex2, 0x00000002
	or ix, ex2
	str.dw ix, [fs_status]
delete_attr_end:
	pop ix
	pop a7
	pop ex2
	pop ex1
	copy sp, bp
	pop bp
	ret

	; ix = source (file name ptr; which file)
	; xl1 = attribute to set
	; ex7 = error code
set_attr:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push ex1
	push ex2
	push a7
	push ix
	xor ex7, ex7
	call inner_search_file
	cmp.b xl7, 0x00
	jmp.ne set_attr_end
	ldi.dw ix, 0x00080000
	lod.b xl2, [ix:a7+31]
	or xl2, xl1
	str.b xl2, [ix:a7+31]
	lod.dw ix, [fs_status]
	ldi.dw ex2, 0x00000002
	or ix, ex2
	str.dw ix, [fs_status]
set_attr_end:
	pop ix
	pop a7
	pop ex2
	pop ex1
	copy sp, bp
	pop bp
	ret

	; ix = source (file name ptr; which file)
	; iy = destination (file name ptr; how rename)
rename_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push a0
	push ex1
	push ex2
	push a7
	push ix
	push iy
	call inner_search_file
	cmp.b xl7, 0x01
	jmp.eq rename_file_end
	copy ix, iy
	call parse_name
	ldi.dw iy, 0x00080000
	add iy, a7
	xor a0, a0
	ldi.dw ix, name_ext
	ldi.dw ex2, 12
rename_file_l:
	lod.b xl1, [ix:a0]
	str.b xl1, [iy:a0]
	inc a0
	dec ex2
	jmp.nz rename_file_l
	xor ex7, ex7
	ldi.dw ix, fs_status
	lod.dw ex1, [ix]
	ldi.dw ex2, 0x00000002
	or ex1, ex2
	str.dw ex1, [ix]
rename_file_end:
	pop iy
	pop ix
	pop a7
	pop ex2
	pop ex1
	pop a0
	pop fl
	copy sp, bp
	pop bp
	ret

	; ix = file name ptr
	; ex1 = cluster ptr
	; ex7 = error code
shrink_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push ex1
	push ex2
	push ex3
	push ex4
	push ex5
	push a7
	push a0
	xor ex7, ex7
	call inner_search_file
	cmp.b xl7, 0x01
	jmp.eq shrink_file_end
	cmp ex1, r0
	jmp.eq shrink_file_end
	ldi.dw ix, 0x00080000
	lod.b xl2, [ix:a7+31]
	ldi.b xl3, 0x01
	and xl2, xl3
	cmp xl2, xl3
	jmp.eq shrink_file_002
	lod.dw ex2, [ix:a7+16]
	cmp ex1, ex2
	jmp.ge shrink_file_013
	sub ex2, ex1
	str.dw ex2, [ix:a7+16]
	copy ex3, ex2
	dec ex3
	lod.dw ex2, [ix:a7+12]
	call chain_offset
	cmp.b xl7, 0x00
	jmp.ne shrink_file_end
	call check_cache
	copy ex3, ex1
	ldi.dw ex1, 0xFFFFFFFF
	ldi.dw ex4, 0x00003FFF
	ldi.dw ix, 0x00070000
	copy a0, ex2
	and a0, ex4
	lsl a0, 2
	lod.dw ex2, [ix:a0]
	str.dw ex1, [ix:a0]
	lod.dw a7, [fs_status]
	ldi.dw ex5, 0x00000003
	or a7, ex5
	str.dw a7, [fs_status]
shrink_file_l:
	call check_cache
	copy a0, ex2
	and a0, ex4
	lsl a0, 2
	lod.dw ex2, [ix:a0]
	str.dw r0, [ix:a0]
	lod.dw a7, [fs_status]
	or a7, ex5
	str.dw a7, [fs_status]
	cmp.dw ex2, 0xFFFFFFFF
	jmp.ne shrink_file_l
shrink_file_end:
	pop a0
	pop a7
	pop ex5
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret
shrink_file_013:
	ldi.b xl7, 0x0D
	jmp shrink_file_end
shrink_file_002:
	ldi.b xl7, 0x02
	jmp shrink_file_end

; ix = file name ptr
; ex1 = clusters ctr (сколько ДОБАВИТЬ)
; ex7 = error code
expand_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push a0
	push a7
	push ex1
	push ex2
	push ex3
	push ex4
	xor ex7, ex7
	cmp ex1, r0
	jmp.eq expand_file_end
	copy ex4, ex1
	call inner_check_capacity
	cmp ex4, ex1
	jmp.gr expand_file_003
	copy ex1, ex4
	call inner_search_file
	cmp.b xl7, 0x00
	jmp.ne expand_file_end
	ldi.dw ix, 0x00080000
	lod.b xl2, [ix:a7+31]
	ldi.b xl3, 0x01
	and xl2, xl3
	cmp xl2, xl3
	jmp.eq expand_file_002
	lod.dw ex4, [ix:a7+12]
	ldi.dw ix, 0x00070000
	ldi.dw ex3, 0x00003FFF
	push ex1
expand_find_last:
	copy ex2, ex4
	call check_cache
	copy a0, ex4
	and a0, ex3
	lsl a0, 2
	lod.dw ex2, [ix:a0]
	cmp.dw ex2, 0xFFFFFFFF
	jmp.eq expand_alloc_l
	cmp ex2, r0
	jmp.eq expand_find_016
	cmp.dw ex2, 0xFFFFFFFE
	jmp.eq expand_find_007
	copy ex4, ex2
	jmp expand_find_last
expand_alloc_l:
	copy ex2, ex4
	call check_cache
	call find_free_cluster
	cmp.b xl7, 0x00
	jmp.ne expand_alloc_full
	copy a0, ex2
	and a0, ex3
	lsl a0, 2
	push ex3
	ldi.dw ex3, 0xFFFFFFFF
	str.dw ex3, [ix:a0]
	pop ex3
	push ex2
	push ex3
	xor ex3, ex3
	inc ex3
	call clr_cluster
	pop ex3
	pop ex2
	push ex2
	copy ex2, ex4
	call check_cache
	copy a0, ex2
	and a0, ex3
	lsl a0, 2
	pop ex2
	str.dw ex2, [ix:a0]
	copy ex4, ex2
	dec ex1
	jmp.nz expand_alloc_l
	pop ex1
	ldi.dw ix, 0x00080000
	lod.dw ex2, [ix:a7+16]
	add ex2, ex1
	str.dw ex2, [ix:a7+16]
	lod.dw ex2, [0x00020028]
	str.dw ex2, [ix:a7+24]
	ldi.dw ix, 0x00060090
	lod.dw ex1, [ix]
	ldi.dw ex2, 0x00000003
	or ex1, ex2
	str.dw ex1, [ix]
	xor ex7, ex7
	jmp expand_file_end
expand_alloc_full:
	pop ex1
	ldi.dw ix, 0x00060090
	lod.dw ex1, [ix]
	ldi.dw ex2, 0x00000001
	or ex1, ex2
	str.dw ex1, [ix]
	xor ex7, ex7
	ldi.b xl7, 0x03
	jmp expand_file_end
expand_find_016:
	pop ex1
	xor ex7, ex7
	ldi.b xl7, 0x10
	jmp expand_file_end
expand_find_007:
	pop ex1
	xor ex7, ex7
	ldi.b xl7, 0x07
	jmp expand_file_end
expand_file_002:
	xor ex7, ex7
	ldi.b xl7, 0x02
	jmp expand_file_end
expand_file_003:
	xor ex7, ex7
	ldi.b xl7, 0x03
expand_file_end:
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	pop a7
	pop a0
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

	; ix = file name ptr
	; iy = source (mem)
	; ex1 = base
	; ex2 = offset
	; ex7 = error code
update_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push iy
	push a7
	push a0
	push ex5
	push ex4
	push ex2
	push ex3
	push ex1
	xor ex7, ex7
	call inner_search_file
	cmp.b xl7, 0x00
	jmp.ne update_file_end
	copy ex4, ex1
	copy ex5, ex2
	ldi.dw ix, 0x00080000
	lod.b xl2, [ix:a7+31]
	ldi.b xl3, 0x01
	and xl2, xl3
	cmp xl2, xl3
	jmp.eq update_file_002
	lod.dw ex2, [ix:a7+12]
	copy ex1, ex2
	copy ex3, ex4
	call chain_offset
	copy ex1, ex2
	cmp.b xl7, 0x00
	jmp.ne update_file_end
	copy ex3, ex5
	call chain_offset
	cmp.b xl7, 0x00
	jmp.ne update_file_end
	copy ex3, ex5
	copy ex2, ex1
	ldi.dw ex4, 0x00003FFF
	ldi.dw ix, 0x00070000
update_file_l:
	call check_cache
	copy a0, ex2
	and a0, ex4
	lsl a0, 2
	push ex2
	push ex3
	push ix
	xor ex3, ex3
	inc ex3
	copy ix, iy
	call wr_cluster
	add.dw iy, 0x00001000
	pop ix
	pop ex3
	pop ex2
	lod.dw ex2, [ix:a0]
	dec ex3
	jmp.nz update_file_l
update_file_end:
	pop ex1
	pop ex3
	pop ex2
	pop ex4
	pop ex5
	pop a0
	pop a7
	pop iy
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret
update_file_002:
	ldi.b xl7, 0x02
	jmp update_file_end

	; ix = file name ptr
	; ex7 = error code
delete_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push iy
	push ex5
	push ex1
	push ex2
	push ex3
	push ex4
	push a7
	xor ex7, ex7
	call inner_search_file
	cmp.b xl7, 0x00
	jmp.ne delete_file_end
	ldi.dw iy, 0x00080000
	lod.b xl2, [iy:a7+31]
	ldi.b xl3, 0x02
	and xl2, xl3
	cmp xl2, xl3
	jmp.eq delete_file_002
	lod.dw ex2, [iy:a7+12]
	call check_chain
	cmp.b xl7, 0x00
	jmp.ne delete_file_end
	ldi.dw ex1, 32
delete_file_rmrec:
	str.b r0, [iy:a7]
	inc a7
	dec ex1
	jmp.nz delete_file_rmrec
	ldi.dw ex4, 0x00003FFF
	ldi.dw iy, 0x00070000
delete_file_l:
	push a7
	ldi.dw ex5, 0x00000001
	lod.dw a7, [fs_status]
	or a7, ex5
	str.dw a7, [fs_status]
	pop a7
	call check_cache
	copy ix, ex2
	and ix, ex4
	lsl ix, 2
	copy ex3, ix
	lod.dw ex2, [iy:ix]
	cmp.dw ex2, 0xFFFFFFFF
	jmp.eq delete_file_eof
	str.dw r0, [iy:ix]
	jmp delete_file_l
delete_file_end:
	pop a7
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	pop ex5
	pop iy
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret
delete_file_eof:
	ldi.dw ex5, 0x00000002
	lod.dw a7, [fs_status]
	or a7, ex5
	str.dw a7, [fs_status]
	str.dw r0, [iy:ix]
	jmp delete_file_end
delete_file_002:
	ldi.b xl7, 0x02
	jmp delete_file_end

	; ix = file name ptr
	; iy = destination
	; ex1 = base
	; ex2 = offset
	; ex7 = error code
load_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push iy
	push ex3
	push ex4
	push ex5
	push a0
	push a7
	xor ex7, ex7
	call inner_search_file
	cmp.b xl7, 0x01
	jmp.eq load_file_end
	copy ex3, ex1
	copy ex4, ex2
	push ex4
	ldi.dw a0, 0x00080000
	lod.dw ex2, [a0:a7+12]
	ldi.dw ex4, 32
	ldi.dw ix, current_record
load_file_currec:
	lod.b xl5, [a0:a7]
	str.b xl5, [ix]
	inc ix
	inc a7
	dec ex4
	jmp.nz load_file_currec
	xor ex7, ex7
	push ex3
	call chain_offset
	pop ex3
	cmp.b xl7, 0x00
	jmp.ne load_file_eh
	pop ex4
	copy ex3, ex4
	call load_chain
	jmp load_file_end
load_file_eh:
	pop ex4
	ldi.dw ex4, 32
	ldi.dw ix, current_record
load_file_eh_l:
	str.b r0, [ix]
	inc ix
	dec ex4
	jmp.nz load_file_eh_l
	jmp load_file_end
load_file_end:
	pop a7
	pop a0
	pop ex5
	pop ex4
	pop ex3
	pop iy
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

	; ix = dir name ptr
	; xl7 = error code
load_dir:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ex1
	push ex2
	push ex3
	push ix
	push iy
	push a7
	call check_dir
	call inner_search_file
	cmp.b xl7, 0x01
	jmp.eq load_dir_end
	ldi.dw ix, 0x00080000
	lod.b xl1, [ix:a7+31]
	ldi.b xl2, 0x10
	and xl1, xl2
	cmp xl1, xl2
	jmp.ne load_dir_014
	lod.dw ex1, [ix:a7+12]
	str.dw ex1, [current_dir_ptr]
	copy ex2, ex1
	ldi.dw iy, current_dirc
	ldi.dw ex3, 8
load_dir_l:
	lod.dw ex1, [ix:a7]
	str.dw ex1, [iy]
	add.dw a7, 4
	add.dw iy, 4
	dec ex3
	jmp.nz load_dir_l
	xor ex3, ex3
	inc ex3
	call rd_cluster
load_dir_end:
	pop a7
	pop iy
	pop ix
	pop ex3
	pop ex2
	pop ex1
	pop fl
	copy sp, bp
	pop bp
	ret
load_dir_014:
	xor ex7, ex7
	ldi.b xl7, 0x0E
	jmp load_dir_end

	; ix = dir name ptr
	; xl7 = error code
delete_dir:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push iy
	push ex1
	push ex2
	push ex3
	push ex6
	push a5
	push a6
	push a7
	call inner_search_file
	cmp.b xl7, 0x01
	jmp.eq delete_dir_end
	copy a5, a7
	ldi.dw iy, 0x00080000
	lod.b xl2, [iy:a7+31]
	ldi.b xl3, 0x02
	push ex2
	and xl2, xl3
	cmp xl2, xl3
	pop ex2
	jmp.eq delete_dir_002
	ldi.b xl3, 0x10
	and xl2, xl3
	cmp xl2, xl3
	jmp.ne delete_dir_014
	lod.dw ex2, [iy:a7+12]
	copy ex6, ex2
	copy a6, ix
	ldi.dw ix, 0x00081000
	push ix
	xor ex3, ex3
	inc ex3
	call rd_cluster
	pop ix
	ldi.dw a7, 0x20
	ldi.dw ex2, 127
deldir_check:
	lod.dw ex1, [ix:a7]
	cmp ex1, r0
	jmp.ne delete_dir_015
	add.dw a7, 32
	dec ex2
	jmp.nz deldir_check
	copy ex2, ex6
	call check_cache
	xor ex3, ex3
	inc ex3
	call clr_cluster
	ldi.dw ix, 0x00080000
	copy a7, a5
	ldi.dw ex1, 8
deldir_l:
	str.dw r0, [ix:a7]
	add.dw a7, 4
	dec ex1
	jmp.nz deldir_l
	ldi.dw ix, 0x00070000
	copy ex1, ex6
	ldi.dw ex3, 0x00003FFF
	and ex1, ex3
	lsl ex1, 2
	str.dw r0, [ix:ex1]
	lod.dw ex1, [fs_status]
	ldi.dw ex2, 0x00000003
	or ex1, ex2
	str.dw ex1, [fs_status]
delete_dir_end:
	pop a7
	pop a6
	pop a5
	pop ex6
	pop ex3
	pop ex2
	pop ex1
	pop iy
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret
delete_dir_014:
	xor ex7, ex7
	ldi.b xl7, 0x0E
	jmp delete_dir_end
delete_dir_015:
	xor ex7, ex7
	ldi.b xl7, 0x0F
	jmp delete_dir_end
delete_dir_002:
	ldi.b xl7, 0x02
	jmp delete_dir_end

	; ix = dir name ptr
	; xl7 = error code
create_dir:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ex6
	push ex1
	push ex2
	push ex3
	push a6
	push iy
	push ix
	copy a6, ix
	ldi.b xl6, 0x10
	call inner_create_file
	copy ix, a6
	call inner_search_file
	ldi.dw iy, 0x00080000
	add iy, a7
	lod.dw ex2, [iy+12]
	copy ex6, ex2
	xor ex3, ex3
	inc ex3
	ldi.dw ix, 0x00081000
	copy a6, ix
	call rd_cluster
	copy iy, a6
	ldi.dw ix, current_dirc
	ldi.dw ex2, 32
create_dir_l:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec ex2
	jmp.nz create_dir_l

	ldi.dw ix, par_dir
	ldi.dw ex2, 12
	copy iy, a6
create_dir_l2:
	lod.b xl1, [ix]
	str.b xl1, [iy]
	inc ix
	inc iy
	dec ex2
	jmp.nz create_dir_l2

	copy ex2, ex6
	xor ex3, ex3
	inc ex3
	ldi.dw ix, 0x00081000
	call wr_cluster
	ldi.dw ix, fs_status
	lod.dw ex1, [ix]
	ldi.dw ex2, 0x00000003
	or ex1, ex2
	lod.dw ex1, [ix]
	pop ix
	pop iy
	pop a6
	pop ex3
	pop ex2
	pop ex1
	pop ex6
	pop fl
	copy sp, bp
	pop bp
	ret

	; ix = file name ptr
	; xl7 = error code
	; xl6 = attributes
create_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push a0
	push a1
	push iy
	push ex1
	push ex2
	push ex3
	xor a0, a0
	xor a1, a1
	ldi.dw iy, 0x00080000
	xor ex2, ex2
	ldi.b xl2, 128
	call inner_search_file
	cmp.b xl7, 0
	jmp.eq create_file_009
create_file_findrec:
	lod.dw ex1, [iy:a0]
	cmp ex1, r0
	jmp.eq create_file_found
	add.dw a0, 32
	dec xl2
	jmp.nz create_file_findrec
	ldi.b xl7, 10
	jmp create_file_end
create_file_found:
	call find_free_cluster
	cmp.b xl7, 0x01
	jmp.ne create_file_mkrec
	ldi.b xl7, 3
	jmp create_file_end
create_file_mkrec: ; Make record
	str.dw ex2, [iy:a0+12] ; Start cluster ptr
	push ex2
	xor ex3, ex3
	inc ex3
	call clr_cluster
	pop ex2
	xor ex1, ex1
	inc ex1
	str.dw ex1, [iy:a0+16] ; Size in clusters ctr
	lod.dw ex1, [0x00020028]
	str.dw ex1, [iy:a0+20] ; Last updated (RTC)
	str.dw ex1, [iy:a0+24] ; Creation (RTC)
	str.b xl6, [iy:a0+31] ; Attributes
	push ix
	push ex2
	ldi.dw ex2, 3
	ldi.dw ix, name_ext
	copy a7, a0
create_file_mkrec_parsename:
	lod.dw ex1, [ix:a1]
	str.dw ex1, [iy:a7]
	add.dw a1, 4
	add.dw a7, 4
	dec ex2
	jmp.nz create_file_mkrec_parsename
	pop ex2
	pop ix
	ldi.dw iy, 0x00070000
	ldi.dw ex3, 0x00003FFF
	and ex2, ex3
	lsl ex2, 2
	xor ex1, ex1
	dec ex1
	str.dw ex1, [iy:ex2]
	ldi.dw ex1, 0x00000003
	lod.dw ex2, [fs_status] ; Mark FAT/Dir-cache as dirty
	or ex2, ex1
	str.dw ex2, [fs_status]
create_file_end:
	pop ex3
	pop ex2
	pop ex1
	pop iy
	pop a1
	pop a0
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret 
create_file_009:
	xor ex7, ex7
	ldi.b xl7, 0x09
	jmp create_file_end

	; ix = file name ptr
	; xl7 = error code
	; xl6 = attributes
inner_create_file:
	push fl
	push ix
	push a0
	push a1
	push iy
	push ex1
	push ex2
	push ex3
	xor a0, a0
	xor a1, a1
	ldi.dw iy, 0x00080000
	xor ex2, ex2
	ldi.b xl2, 128
	call inner_search_file
	cmp.b xl7, 0
	jmp.eq inner_create_file_009
inner_create_file_findrec:
	lod.dw ex1, [iy:a0]
	cmp ex1, r0
	jmp.eq inner_create_file_found
	add.dw a0, 32
	dec xl2
	jmp.nz inner_create_file_findrec
	ldi.b xl7, 10
	jmp inner_create_file_end
inner_create_file_found:
	call find_free_cluster
	cmp.b xl7, 0x01
	jmp.ne inner_create_file_mkrec
	ldi.b xl7, 3
	jmp inner_create_file_end
inner_create_file_mkrec: ; Make record
	str.dw ex2, [iy:a0+12] ; Start cluster ptr
	push ex2
	xor ex3, ex3
	inc ex3
	call clr_cluster
	pop ex2
	xor ex1, ex1
	inc ex1
	str.dw ex1, [iy:a0+16] ; Size in clusters ctr
	lod.dw ex1, [0x00020028]
	str.dw ex1, [iy:a0+20] ; Last updated (RTC)
	str.dw ex1, [iy:a0+24] ; Creation (RTC)
	str.b xl6, [iy:a0+31] ; Attributes
	push ix
	push ex2
	ldi.dw ex2, 3
	ldi.dw ix, name_ext
	copy a7, a0
inner_create_file_mkrec_parsename:
	lod.dw ex1, [ix:a1]
	str.dw ex1, [iy:a7]
	add.dw a1, 4
	add.dw a7, 4
	dec ex2
	jmp.nz inner_create_file_mkrec_parsename
	pop ex2
	pop ix
	ldi.dw iy, 0x00070000
	ldi.dw ex3, 0x00003FFF
	and ex2, ex3
	lsl ex2, 2
	xor ex1, ex1
	dec ex1
	str.dw ex1, [iy:ex2]
	ldi.dw ex1, 0x00000003
	lod.dw ex2, [fs_status] ; Mark FAT/Dir-cache as dirty
	or ex2, ex1
	str.dw ex2, [fs_status]
inner_create_file_end:
	pop ex3
	pop ex2
	pop ex1
	pop iy
	pop a1
	pop a0
	pop ix
	pop fl
	ret 
inner_create_file_009:
	xor ex7, ex7
	ldi.b xl7, 0x09
	jmp inner_create_file_end

	; ix = file name ptr
	; returns 1 in ex7 if file not found, 0 if file found
	; returns directory table offset in a7
search_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push iy
	push ix
	push ex1
	push ex2
	push ex3
	push ex4
	push a0
	push a1
	push a2
	ldi.dw iy, 0x00080000
	xor ex7, ex7
	xor ex3, ex3
	ldi.b xl3, 12
	ldi.b xl4, 128
	xor a0, a0
	call parse_name
	ldi.dw ix, name_ext
search_file_mainl:
	copy a1, a0
	xor a2, a2
search_file_l:
	lod.b xl1, [ix:a2]
	lod.b xl2, [iy:a1]
	cmp xl1, xl2
	jmp.ne search_file_skip
	inc a1
	inc a2
	dec xl3
	jmp.nz search_file_l
	xor ex7, ex7
	copy a7, a0
	jmp search_file_end
search_file_skip:
	ldi.b xl3, 12
	add.dw a0, 32
	dec xl4
	jmp.nz search_file_mainl
	ldi.b xl7, 0x01
search_file_end:
	pop a2
	pop a1
	pop a0
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	pop ix
	pop iy
	pop fl
	copy sp, bp
	pop bp
	ret

	; ix = file name ptr
	; returns 1 in ex7 if file not found, 0 if file found
	; returns directory table offset in a7
inner_search_file:
	push fl
	push iy
	push ix
	push ex1
	push ex2
	push ex3
	push ex4
	push a0
	push a1
	push a2
	ldi.dw iy, 0x00080000
	xor ex7, ex7
	xor ex3, ex3
	ldi.b xl3, 12
	ldi.b xl4, 128
	xor a0, a0
	call parse_name
	ldi.dw ix, name_ext
	xor ex1, ex1
	xor ex2, ex2
inner_search_file_mainl:
	copy a1, a0
	xor a2, a2
inner_search_file_l:
	lod.b xl1, [ix:a2]
	lod.b xl2, [iy:a1]
	cmp xl1, xl2
	jmp.ne inner_search_file_skip
	inc a1
	inc a2
	dec xl3
	jmp.nz inner_search_file_l
	xor ex7, ex7
	copy a7, a0
	jmp inner_search_file_end
inner_search_file_skip:
	ldi.b xl3, 12
	add.dw a0, 32
	dec xl4
	jmp.nz inner_search_file_mainl
	ldi.b xl7, 0x01
inner_search_file_end:
	pop a2
	pop a1
	pop a0
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	pop ix
	pop iy
	pop fl
	ret

format_disk:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push a0
	push ex3
	push ex2
	str.dw ex1, [0x00020116]
	xor ex1, ex1
	lod.dw ex3, [0x00020118]
	add.dw ex3, 4095
	lsr ex3, 12
	inc ex3
	xor ex2, ex2
	inc ex2
	inc ex2
	call clr_cluster
	pop ex2
	pop ex3
	pop a0
	pop fl
	copy sp, bp
	pop bp
	ret

	; returns free space in clusters in ex1
check_capacity:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push ex7
	push ex2
	push ex3
	push a0
	push ex4
	ldi.dw ex4, 0x0000FFFF
	xor ex1, ex1
	ldi.dw ix, 0x00070000
	lod.dw ex2, [fat_size]
	cmp ex2, r0
	jmp.eq check_capacity_end
	copy ex3, ex2
	lsl ex3, 10
	inc ex2
	inc ex2
	inc ex2
	copy a0, ex2
	lsl a0, 2
	sub ex3, ex2
check_capacity_l:
	call check_cache
	lod.dw ex7, [ix:a0]
	cmp ex7, r0
	jmp.ne check_capacity_next
	inc ex1
check_capacity_next:
	inc ex2
	add.dw a0, 4
	and a0, ex4
	dec ex3
	jmp.nz check_capacity_l
check_capacity_end:
	pop ex4
	pop a0
	pop ex3
	pop ex2
	pop ex7
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

	; returns free space in clusters in ex1
inner_check_capacity:
	push fl
	push ix
	push ex7
	push ex2
	push ex3
	push a0
	push ex4
	ldi.dw ex4, 0x0000FFFF
	xor ex1, ex1
	ldi.dw ix, 0x00070000
	lod.dw ex2, [fat_size]
	cmp ex2, r0
	jmp.eq inner_check_capacity_end
	copy ex3, ex2
	lsl ex3, 10
	inc ex2
	inc ex2
	inc ex2
	copy a0, ex2
	lsl a0, 2
	sub ex3, ex2
inner_check_capacity_l:
	call check_cache
	lod.dw ex7, [ix:a0]
	cmp ex7, r0
	jmp.ne inner_check_capacity_next
	inc ex1
inner_check_capacity_next:
	inc ex2
	add.dw a0, 4
	and a0, ex4
	dec ex3
	jmp.nz inner_check_capacity_l
inner_check_capacity_end:
	pop ex4
	pop a0
	pop ex3
	pop ex2
	pop ex7
	pop ix
	pop fl
	ret

	; iy = dest
files_list:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push a0
	push ex1
	push ex2
	xor a0, a0
	ldi.dw ix, 0x00080000
	ldi.dw ex2, 0x00000400
files_list_l:
	lod.dw ex1, [ix:a0]
	str.dw ex1, [iy:a0]
	add.dw a0, 4
	dec ex2
	jmp.nz files_list_l
	pop ex2
	pop ex1
	pop a0
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

	; iy = dest
current_file:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push a0
	push a1
	push ex1
	ldi.dw ix, current_record
	xor a0, a0
	copy a1, a0
	copy ex1, a0
	ldi.b a1, 0x08
current_file_l:
	lod.dw ex1, [ix:a0]
	str.dw ex1, [iy:a0]
	add.b a0, 0x04
	dec a1
	jmp.nz current_file_l
	pop ex1
	pop a1
	pop a0
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

	; iy = dest
current_dir:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ix
	push a0
	push a1
	push ex1
	ldi.dw ix, current_dirc
	xor a0, a0
	copy a1, a0
	copy ex1, a0
	ldi.b a1, 0x08
current_dir_l:
	lod.dw ex1, [ix:a0]
	str.dw ex1, [iy:a0]
	add.b a0, 0x04
	dec a1
	jmp.nz current_dir_l
	pop ex1
	pop a1
	pop a0
	pop ix
	pop fl
	copy sp, bp
	pop bp
	ret

	; ex2 = cluster ptr
	; returns 1 in ex7 if cache hit, 0 if cache miss
check_cache:
	push fl
	push ex1
	push ex2
	push ix
	xor ex7, ex7
	copy ex1, ex2
	lsr ex1, 14
	ldi.dw ix, current_fat_page
	lod.dw ex2, [ix]
	cmp ex1, ex2
	jmp.eq cache_hit
cache_miss:
	call load_fat_cache
	; inc ex7
	; I HATE THIS FUCKING COMMAND "inc ex7". THESE STUPID BASTARD 2 BYTES, BURIED WAY OUT IN THE MIDDLE OF NOWHERE, CAUSED ME SOME FUCKING REAL TROUBLE
	; just kill yourself.
cache_hit:
	pop ix
	pop ex2
	pop ex1
	pop fl
	ret
	; ex1 = cache page ptr
; ex1 = cache page ptr
load_fat_cache:
	push ex2
	push ex3
	push ex4
	push ix
	call flush_fat_cache
	ldi.dw ix, current_fat_page
	str.dw ex1, [ix]
	copy ex4, ex1
	lsl ex4, 4
	lod.dw ex3, [fat_size]
	cmp ex4, ex3
	jmp.ge load_fat_cache_end
	sub ex3, ex4
	cmp.dw ex3, 16
	jmp.ls load_fat_cache_rd
	ldi.dw ex3, 16
load_fat_cache_rd:
	ldi.dw ix, 0x00070000
	copy ex2, ex4
	inc ex2
	inc ex2
	call rd_cluster
load_fat_cache_end:
	pop ix
	pop ex4
	pop ex3
	pop ex2
	ret
flush_fat_cache:
	push ex1
	push ex2
	push ex3
	push ex4
	push ix
	ldi.dw ix, fs_status
	ldi.dw ex2, 1
	lod.dw ex1, [ix]
	and ex1, ex2
	cmp ex1, ex2
	jmp.ne flush_fat_cache_end
	ldi.dw ix, current_fat_page
	lod.dw ex4, [ix]
	lsl ex4, 4
	lod.dw ex3, [fat_size]
	cmp ex4, ex3
	jmp.ge flush_fat_cache_clr
	sub ex3, ex4
	cmp.dw ex3, 16
	jmp.ls flush_fat_cache_wr
	ldi.dw ex3, 16
flush_fat_cache_wr:
	ldi.dw ix, 0x00070000
	copy ex2, ex4
	inc ex2
	inc ex2
	call wr_cluster
flush_fat_cache_clr:
	lod.dw ex1, [fs_status]
	ldi.dw ex2, 0xFFFFFFFE
	and ex1, ex2
	str.dw ex1, [fs_status]
flush_fat_cache_end:
	pop ix
	pop ex4
	pop ex3
	pop ex2
	pop ex1
	ret

	; ix = source ptr
parse_name:
	push fl
	push iy
	push ex1
	push a0
	push a1
	push ex2
	xor ex2, ex2
	xor ex7, ex7
	xor a0, a0
	xor a1, a1
	ldi.b xl2, 8
	ldi.dw iy, name_ext
parse_name_l:
	lod.b xl1, [ix:a0]
	cmp.b xl1, 0x2E
	jmp.eq parse_name_left
	cmp.b xl1, 0x00
	jmp.eq parse_name_end
	cmp.b xl1, 0x04
	jmp.eq parse_name_end
	str.b xl1, [iy:a1]
	inc a0
	inc a1
	dec ex2
	jmp.nz parse_name_l

parse_name_findpoint:
	lod.b xl1, [ix:a0]
	cmp.b xl1, 0x00
	jmp.eq parse_name_findpoint_end
	cmp.b xl1, 0x04
	jmp.eq parse_name_findpoint_end
	cmp.b xl1, 0x2E
	jmp.eq parse_name_findpoint_end
	inc a0
	jmp parse_name_findpoint
parse_name_findpoint_end:
	inc a0
parse_name_ret:
	ldi.b xl2, 4
parse_ext_l:
    lod.b xl1, [ix:a0]
    cmp.b xl1, 0x00
    jmp.eq parse_ext_left
    cmp.b xl1, 0x04
    jmp.eq parse_ext_left
    str.b xl1, [iy:a1]
    inc a0
    inc a1
    dec ex2
    jmp.nz parse_ext_l
parse_ext_ret:
	pop ex2
	pop a1
	pop a0
	pop ex1
	pop iy
	pop fl
	ret
parse_name_left:
	inc a0
	ldi.b xl1, 0x20
parse_name_left_l:
	str.b xl1, [iy:a1]
	inc a1
	dec ex2
	jmp.nz parse_name_left_l
	jmp parse_name_ret
parse_ext_left:
	cmp ex2, r0
	jmp.eq parse_ext_ret
	ldi.b xl1, 0x20
parse_ext_left_l:
	str.b xl1, [iy:a1]
	inc a1
	dec ex2
	jmp.nz parse_ext_left_l
	jmp parse_ext_ret
parse_name_end:
	inc a0
	ldi.b xl1, 0x20
	add.dw ex2, 4
parse_name_end_l:
	str.b xl1, [iy:a1]
	inc a1
	dec ex2
	jmp.nz parse_name_end_l
	jmp parse_ext_ret

	; ex7 = 1 if not found; 0 if found
	; ex2 = free cluster ptr
find_free_cluster:
	push fl
	push ex1
	push ex3
	push ix
	push a0
	push ex4
	ldi.dw ex4, 0x0000FFFF
	ldi.dw ix, 0x00070000
	xor ex7, ex7
	lod.dw ex2, [fat_size]
	copy ex3, ex2
	lsl ex3, 10
	inc ex2
	inc ex2
	inc ex2
	copy a0, ex2
	lsl a0, 2
	sub ex3, ex2
find_free_cluster_l:
	call check_cache
	lod.dw ex1, [ix:a0]
	cmp ex1, r0
	jmp.eq find_free_cluster_end
	inc ex2
	add.dw a0, 4
	and a0, ex4
	dec ex3
	jmp.nz find_free_cluster_l
	ldi.b xl7, 1
	xor ex2, ex2
	jmp find_free_cluster_end
find_free_cluster_end:
	pop ex4
	pop a0
	pop ix
	pop ex3
	pop ex1
	pop fl
	ret

check_dir:
	push fl
	push ex1
	push ix
	push ex2
	push ex3
	push ex4
	str.dw ex1, [fs_status]
	ldi.dw ex2, 0x00000002
	and ex1, ex2
	xor ex2, ex2
	cmp ex1, ex2
	jmp.eq check_dir_end
flush_dir:
	str.dw ex1, [fs_status]
	ldi.dw ex2, 0xFFFFFFFD
	and ex1, ex2
	ldi.dw ix, 0x00080000
	lod.dw ex2, [current_dir_ptr]
	xor ex3, ex3
	inc ex3
	call wr_cluster
check_dir_end:
	pop ex4
	pop ex3
	pop ex2
	pop ix
	pop ex1
	pop fl
	ret

	; iy = destination
	; ex2 = cluster ptr
	; ex3 = cluster ctr
	; ex7 = error code
load_chain:
	push ix
	push a0
	push a1
	push ex1
	push ex4
	push ex5
	xor ex7, ex7
	copy ix, iy
	ldi.dw ex4, 0x00003FFF
	ldi.dw a1, 0x00070000
load_chain_l:
	call check_cache
	copy a0, ex2
	and a0, ex4
	lsl a0, 2
	lod.dw ex1, [a1:a0]
	cmp.dw ex1, 0x00000000
	jmp.eq load_chain_016
	cmp.dw ex1, 0xFFFFFFFE
	jmp.eq load_chain_007
	cmp.dw ex1, 0xFFFFFFFF
	jmp.eq load_chain_0xFFFFFFFF
	push ex2
	push ex3
	push ix
	xor ex3, ex3
	inc ex3
	call rd_cluster
	pop ix
	pop ex3
	pop ex2
	add.dw ix, 0x00001000
	copy ex2, ex1
	dec ex3
	jmp.nz load_chain_l 
load_chain_end:
	pop ex5
	pop ex4
	pop ex1
	pop a1
	pop a0
	pop ix
	ret
load_chain_016:
	ldi.b xl7, 0x10
	jmp load_chain_end
load_chain_007:
	ldi.b xl7, 0x07
	jmp load_chain_end
load_chain_0xFFFFFFFF:
	push ex2
	xor ex3, ex3
	inc ex3
	call rd_cluster
	add.dw ix, 0x00001000
	pop ex2
	jmp load_chain_end

	; ex2 = cluster ptr
	; ex3 = offset
	; ex7 = error code
chain_offset:
	push ix
	push ex1
	push ex4
	push a0
	cmp ex3, r0
	jmp.eq chain_offset_end
	xor ex7, ex7
	ldi.dw ix, 0x00070000
	ldi.dw ex4, 0x00003FFF
chain_offset_check:
	call check_cache
	copy a0, ex2
	and a0, ex4
	lsl a0, 2
	lod.dw ex1, [ix:a0]
	cmp ex1, r0
	jmp.eq chain_offset_016
	cmp.dw ex1, 0xFFFFFFFF
	jmp.eq chain_offset_013
	cmp.dw ex1, 0xFFFFFFFE
	jmp.eq chain_offset_007
	copy ex2, ex1
	dec ex3
	jmp.nz chain_offset_check
chain_offset_end:
	pop a0
	pop ex4
	pop ex1
	pop ix
	ret
chain_offset_016:
	ldi.b xl7, 0x10
	jmp chain_offset_end
chain_offset_013:
	ldi.b xl7, 0x0D
	jmp chain_offset_end
chain_offset_007:
	ldi.b xl7, 0x07
	jmp chain_offset_end

	; ex2 = cluster ptr
	; ex7 = error code
check_chain:
	push ex2
	push ex3
	push ix
	push a0
	xor ex7, ex7
	ldi.dw ex3, 0x00003FFF
	ldi.dw ix, 0x00070000
check_chain_l:
	call check_cache
	copy a0, ex2
	and a0, ex3
	lsl a0, 2
	lod.dw ex2, [ix:a0]
	cmp.dw ex2, 0x00000000
	jmp.eq check_chain_016
	cmp.dw ex2, 0xFFFFFFFF
	jmp.eq check_chain_end
check_chain_end:
	pop a0
	pop ix
	pop ex3
	pop ex2
	ret
check_chain_016:
	ldi.b xl7, 0x10
	jmp check_chain_end

breakpoint:
	ldi.dw idtr, 0x12345678
	halt

print:
	push bp
	copy bp, sp
	ldi.dw sp, 0x00062000
	push fl
	push ex1
print_l:
	lod.b xl1, [ix]
	inc ix
	cmp.b xl1, 0x00
	jmp.eq print_end
	str.b xl1, [0x00020018]
	jmp print_l
print_end:
	pop ex1
	pop fl
	copy sp, bp
	pop bp
	ret