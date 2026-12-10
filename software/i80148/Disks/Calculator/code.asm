; =====================================================
; i80148 compact calculator
; - integer mode only
; - backspace
; - silent state clear: C / c / ESC
; - no FPU
; Load address: 0x00060000
; =====================================================

.ORG 0x00060000

.text

_start:
    CLI
    LDI.DW SP, 0x000FFF00
    LDI.DW IX, 0x00060400
    LDI.DW EX2, 1
    LDI.DW EX3, 8
    LOD.DW A1, [0x00030104]
    CALLR A1
    LDI.B XL1, 0x04
    STR.B XL1, [0x00020019]

    LDI.DW A0, welcome
    CALL print_string

main_loop:
    CALL get_char

    ; No input
    CMP.B A0, 0
    JMP.EQ main_loop

    ; Enter
    CMP.B A0, 0x0D
    JMP.NE chk_eq2
    CALL handle_eq
    JMP main_loop

chk_eq2:
    CMP.B A0, 0x3D       ; '='
    JMP.NE chk_bs1
    CALL handle_eq
    JMP main_loop

chk_bs1:
    CMP.B A0, 0x08       ; Backspace
    JMP.NE chk_bs2
    CALL handle_backspace
    JMP main_loop

chk_bs2:
    CMP.B A0, 0x7F       ; Delete / alternative backspace
    JMP.NE chk_clear1
    CALL handle_backspace
    JMP main_loop

; -----------------------------------------------------
; Silent state clear.
; -----------------------------------------------------

chk_clear1:
    CMP.B A0, 0x43       ; 'C'
    JMP.NE chk_clear2
    CALL reset_state
    JMP main_loop

chk_clear2:
    CMP.B A0, 0x63       ; 'c'
    JMP.NE chk_clear3
    CALL reset_state
    JMP main_loop

chk_clear3:
    CMP.B A0, 0x1B       ; ESC
    JMP.NE chk_add
    CALL reset_state
    JMP main_loop

chk_add:
    CMP.B A0, 0x2B       ; '+'
    JMP.NE chk_sub
    CALL handle_op
    JMP main_loop

chk_sub:
    CMP.B A0, 0x2D       ; '-'
    JMP.NE chk_mul
    CALL handle_op
    JMP main_loop

chk_mul:
    CMP.B A0, 0x2A       ; '*'
    JMP.NE chk_div
    CALL handle_op
    JMP main_loop

chk_div:
    CMP.B A0, 0x2F       ; '/'
    JMP.NE chk_digit_low
    CALL handle_op
    JMP main_loop

chk_digit_low:
    CMP.B A0, 0x30       ; '0'
    JMP.LS main_loop

    CMP.B A0, 0x39       ; '9'
    JMP.GR main_loop

    CALL handle_digit
    JMP main_loop

    HALT


; =====================================================
; Input
; =====================================================

get_char:
    LOD.B XL1, [0x0002000B]   ; KBD_ASCII
    COPY A0, XL1
    RET


; =====================================================
; Digit input
; =====================================================

handle_digit:
    ; Echo digit
    STR.B A0, [0x00020018]

    PUSH EX1
    PUSH EX2

    COPY EX1, A0
    SUB.B XL1, 0x30

    LOD.DW EX2, [cur]
    LDI.DW EX3, 10
    MUL EX2, EX3
    ADD EX2, EX1

    STR.DW EX2, [cur]

    LDI.B XL1, 1
    STR.B XL1, [has_cur]

    POP EX2
    POP EX1
    RET


; =====================================================
; Backspace
; =====================================================

handle_backspace:
    LOD.B XL1, [has_cur]
    CMP.B XL1, 0
    JMP.EQ hb_done

    ; cur = cur / 10
    LOD.DW EX1, [cur]
    LDI.DW EX2, 10
    DIV EX1, EX2
    STR.DW EX1, [cur]

    ; If number became zero, clear has_cur
    CMP.DW EX1, 0
    JMP.NE hb_vis
    STR.B R0, [has_cur]

hb_vis:
    ; Simple visual erase:
    ; move cursor left, print space, move cursor left again.
    LOD.DW EX1, [0x00020068]   ; TERM_POS_X
    CMP.DW EX1, 0
    JMP.EQ hb_done

    DEC EX1
    STR.DW EX1, [0x00020068]

    LDI.B A0, 0x20             ; space
    STR.B A0, [0x00020018]

    STR.DW EX1, [0x00020068]

hb_done:
    RET


; =====================================================
; Operator input
; =====================================================

handle_op:
    ; Echo operator
    STR.B A0, [0x00020018]

    PUSH A0

    LOD.B XL1, [has_cur]
    CMP.B XL1, 1
    JMP.NE hop_set_op

    LOD.B XL1, [op]
    CMP.B XL1, 0
    JMP.NE hop_apply

    ; First operator: acc = cur
    LOD.DW EX1, [cur]
    STR.DW EX1, [acc]
    JMP hop_clear

hop_apply:
    CALL apply_pending

hop_clear:
    STR.DW R0, [cur]
    STR.B R0, [has_cur]

hop_set_op:
    POP A0
    STR.B A0, [op]
    RET


; =====================================================
; Equals
; =====================================================

handle_eq:
    CALL print_nl

    LOD.B XL1, [has_cur]
    CMP.B XL1, 1
    JMP.NE eq_show

    LOD.B XL1, [op]
    CMP.B XL1, 0
    JMP.NE eq_apply

    LOD.DW EX1, [cur]
    STR.DW EX1, [acc]
    JMP eq_show

eq_apply:
    CALL apply_pending

eq_show:
    LDI.B A0, 0x3D       ; '='
    STR.B A0, [0x00020018]

    LOD.DW A0, [acc]
    CALL print_int
    CALL print_nl

    ; After '=' start new input, but keep acc for chaining
    STR.DW R0, [cur]
    STR.B R0, [has_cur]
    STR.B R0, [op]

    RET


; =====================================================
; Reset calculator state
; Needed for clear and for division-by-zero recovery.
; =====================================================

reset_state:
    STR.DW R0, [acc]
    STR.DW R0, [cur]
    STR.B R0, [op]
    STR.B R0, [has_cur]
    RET


; =====================================================
; Apply pending operation
; acc = acc op cur
; =====================================================

apply_pending:
    LOD.B XL1, [op]
    CMP.B XL1, 0
    JMP.EQ ap_done

    COPY A2, XL1

    ; Division by zero check
    CMP.B A2, 0x2F       ; '/'
    JMP.NE ap_notdiv

    LOD.DW EX2, [cur]
    CMP.DW EX2, 0
    JMP.EQ ap_div_zero

ap_notdiv:
    LOD.DW EX1, [acc]
    LOD.DW EX2, [cur]

    CMP.B A2, 0x2B       ; '+'
    JMP.EQ ap_add

    CMP.B A2, 0x2D       ; '-'
    JMP.EQ ap_sub

    CMP.B A2, 0x2A       ; '*'
    JMP.EQ ap_mul

    ; '/' fallback
    IDIV EX1, EX2
    STR.DW EX1, [acc]
    JMP ap_done

ap_add:
    ADD EX1, EX2
    STR.DW EX1, [acc]
    JMP ap_done

ap_sub:
    SUB EX1, EX2
    STR.DW EX1, [acc]
    JMP ap_done

ap_mul:
    IMUL EX1, EX2
    STR.DW EX1, [acc]
    JMP ap_done

ap_div_zero:
    CALL print_nl
    LDI.DW A0, err_divzero
    CALL print_string
    CALL reset_state

ap_done:
    RET


; =====================================================
; Printing
; =====================================================

print_string:
    PUSH IX
    COPY IX, A0

ps_loop:
    LOD.B XL1, [IX]
    CMP.B XL1, 0
    JMP.EQ ps_done

    STR.B XL1, [0x00020018]
    INC IX
    JMP ps_loop

ps_done:
    POP IX
    RET


print_nl:
    LDI.B A0, 0x0D
    STR.B A0, [0x00020018]

    LDI.B A0, 0x0A
    STR.B A0, [0x00020018]

    RET


print_int:
    PUSH EX1
    PUSH EX2
    PUSH EX3

    COPY EX1, A0

    ; Sign check
    ICMP.DW EX1, 0
    JMP.GE pi_nonneg

    LDI.B A0, 0x2D
    STR.B A0, [0x00020018]

    ; EX1 = -EX1
    LDI.DW EX2, 0
    SUB EX2, EX1
    COPY EX1, EX2

pi_nonneg:
    CMP.DW EX1, 0
    JMP.NZ pi_not_zero

    LDI.B A0, 0x30
    STR.B A0, [0x00020018]
    JMP pi_done

pi_not_zero:
    LDI.DW A1, 10
    LDI.DW A2, 0x30
    LDI.DW EX2, 0          ; digit counter

pi_loop:
    COPY EX3, EX1
    DIV EX1, A1
    REM EX3, A1
    ADD EX3, A2

    PUSH EX3
    INC EX2

    CMP.DW EX1, 0
    JMP.NZ pi_loop

pi_print:
    CMP.DW EX2, 0
    JMP.EQ pi_done

    POP EX3
    STR.B XL3, [0x00020018]
    DEC EX2
    JMP pi_print

pi_done:
    POP EX3
    POP EX2
    POP EX1
    RET


; =====================================================
; Data
; =====================================================

.data

acc:
    .dd 0

cur:
    .dd 0

op:
    .db 0

has_cur:
    .db 0

welcome:
    .db "i80148 calc", 13, 10
    .db "+ - * / = BS C", 13, 10, 0

err_divzero:
    .db "Div0", 13, 10, 0