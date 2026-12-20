;==============================================================================
;  PROJECT  : CINEMA / BUS SEAT RESERVATION & TICKETING SYSTEM
;  PLATFORM : emu8086  
;  AUTHOR   : Silva, Castillejo, Aviles -  BSCS 3-1N, PUP
;==============================================================================

;------------------------------------------------------------------------------
;  MACRO  SHOW  - print a '$'-terminated string (keeps DX/AX untouched)
;------------------------------------------------------------------------------
SHOW MACRO msg
    push dx
    mov  dx, offset msg
    call PRINT_STR
    pop  dx
ENDM

.MODEL SMALL
.STACK 100h

;==============================================================================
;                                   DATA
;==============================================================================
.DATA
    ;---------------------------- constants (EQU) -----------------------------
    ROWS_N      EQU 4               ; rows A..D
    COLS_N      EQU 5               ; columns 1..5
    SEATS_N     EQU 20              ; ROWS_N * COLS_N
    BASE_PRICE  EQU 400             ; regular fare (change to 300 / 500 if needed)
    NAME_LEN    EQU 16              ; bytes reserved per passenger name
    ID_MIN      EQU 1001            ; lowest valid Ticket ID
    ID_MAX      EQU 9999            ; highest valid Ticket ID
    MF_PAGE     EQU 9               ; manifest rows per screen page

    ;------------------------- main data structures ---------------------------
    SEAT_TICKETS   DW 20 DUP(0)     ; Ticket ID per seat (0 = [O] vacant, <>0 = [X])
    PASS_NAMES     DB 320 DUP('$')  ; 20 seats x 16 bytes, '$'-padded names
    SEAT_TIER      DB 20 DUP(0)     ; 1 = Regular, 2 = Student/Senior (25% off)
    SEAT_FARE      DW 20 DUP(0)     ; exact fare paid (used for exact refunds)
    ROW_MASKS      DB 4 DUP(0)      ; bit0..bit4 = columns 1..5, 1 = reserved
    TOTAL_REVENUE  DW 0             ; net ticket sales (0..65535)
    RESERVED_COUNT DW 0             ; number of [X] seats (0..20)

    ;---------------------------- working variables ---------------------------
    num_min    DW 0                  ; lower bound for INPUT_NUM
    num_max    DW 0                  ; upper bound for INPUT_NUM
    err_msg    DW 0                  ; error message offset for validators
    cur_row   DB 0                  ; chosen row    0..3
    cur_col   DB 0                  ; chosen column 0..4
    cur_idx   DW 0                  ; row-major Index 0..19
    cur_id    DW 0                  ; Ticket ID being processed
    cur_tier  DB 0                  ; ticket tier being processed
    cur_fare  DW 0                  ; fare being processed
    page_cnt  DB 0                  ; rows printed on the current manifest page
    shown_cnt DW 0                  ; total manifest rows printed
    reg_cnt   DW 0                  ; active Regular ticket count (Tier 1)
    disc_cnt  DW 0                  ; active Student/Senior ticket count (Tier 2)
    inbuf     DB 40, 0, 41 DUP(0)   ; DOS buffered-input block (max 39 chars)
    name_tmp  DB 16 DUP('$')        ; validated name waiting to be stored

    ;------------------------------ screen text -------------------------------
    LINE_DASH   DB '----------------------------------------',13,10,'$'
    LINE_EQ     DB '========================================',13,10,'$'
    MENU_TITLE  DB '   8086 SEAT RESERVATION & TICKETING',13,10,'$'
    MENU_ITEMS  DB ' [1] View Live Visual Seat Map',13,10
                DB ' [2] Reserve Seat & Issue Ticket',13,10
                DB ' [3] Cancel Reservation & Refund',13,10
                DB ' [4] Search Reservation by Ticket ID',13,10
                DB ' [5] View Daily Manifest & Summary',13,10
                DB ' [6] Exit Program',13,10,'$'
    MSG_CHOICE  DB 'Enter Choice: $'

    MAP_TITLE   DB '        SCREEN / COACH SEAT MAP',13,10,'$'
    RES_TITLE   DB '       RESERVE SEAT & ISSUE TICKET',13,10,'$'
    CAN_TITLE   DB '       CANCEL RESERVATION & REFUND',13,10,'$'
    SRC_TITLE   DB '     SEARCH RESERVATION BY TICKET ID',13,10,'$'
    MAN_TITLE   DB '   DAILY MANIFEST & TICKETING SUMMARY',13,10,'$'
    PASS_TITLE  DB '        OFFICIAL BOARDING PASS',13,10,'$'
    DTL_TITLE   DB '          TICKET DETAILS',13,10,'$'

    MAP_COLHDR  DB '        1     2     3     4     5',13,10,'$'
    MAP_BORDER  DB '     +-----+-----+-----+-----+-----+',13,10,'$'
    MAP_ROWPRE  DB '  $'
    MAP_ROWPOST DB '  |$'
    CELL_O      DB ' [O] |$'
    CELL_X      DB ' [X] |$'
    MAP_LEGEND  DB '  Legend: [O] = Vacant   [X] = Reserved',13,10,'$'
    MSG_AVAIL   DB '  Available: $'
    MSG_RESV    DB ' / 20   |   Reserved: $'

    ;-------------------------------- prompts ---------------------------------
    MSG_ROW     DB 'Enter Row Letter (A-D): $'
    MSG_COL     DB 'Enter Seat Column (1-5): $'
    MSG_ID      DB 'Enter Ticket ID (1001-9999): $'
    MSG_CAN_ID   DB 'Enter Ticket ID to Cancel (1001-9999): $'
    MSG_CAN_MODE DB 'Cancel by: [1] Ticket ID  [2] Seat (Row/Col)',13,10,'Enter Choice [1-2]: $'
    MSG_CONFIRM  DB 'Confirm cancel? (Y/N): $'
    MSG_NAME    DB 'Enter Passenger Name (Max 16 chars): $'
    MSG_TIER_A  DB 'Ticket Tier: 1 = Regular (PHP $'
    MSG_TIER_B  DB '), 2 = Student/Senior (25% OFF = PHP $'
    MSG_TIER_C  DB ')',13,10,'$'
    MSG_TIER    DB 'Select Ticket Tier [1-2]: $'

    ;------------------------ error / status messages -------------------------
    ERR_MENU     DB '[ERR] Invalid choice. Enter a number from 1 to 6 only.',13,10,'$'
    ERR_ROW      DB '[ERR] Invalid row letter. Enter A, B, C, or D only.',13,10,'$'
    ERR_COL      DB '[ERR] Invalid column. Enter a number from 1 to 5 only.',13,10,'$'
    ERR_ID       DB '[ERR] Invalid Ticket ID. Enter 4 digits (1001-9999), no leading zeros.',13,10,'$'
    ERR_TIER     DB '[ERR] Invalid tier. Enter 1 (Regular) or 2 (Student/Senior) only.',13,10,'$'
    ERR_NAME_EMP DB '[ERR] Name cannot be empty. Enter 1 to 16 characters.',13,10,'$'
    ERR_NAME_LEN DB '[ERR] Name is too long. Maximum is 16 characters.',13,10,'$'
    ERR_NAME_CHR DB "[ERR] Invalid name. Start with a letter; use letters, space, '.', '-', or ''' only.",13,10,'$'
    ERR_SOLDOUT  DB '[ERR] All 20 seats are reserved (sold out). Cancel a reservation first.',13,10,'$'
    ERR_TAKEN_A  DB '[ERR] Seat $'
    ERR_TAKEN_B  DB ' is already reserved. Please choose a vacant [O] seat.',13,10,'$'
    ERR_DUPID    DB '[ERR] Ticket ID already in use. Enter a different ID (1001-9999).',13,10,'$'
    ERR_NOTFOUND DB '[ERR] Ticket ID not found. Check Option [5] Daily Manifest and try again.',13,10,'$'
    ERR_NO_RES   DB '[ERR] No active reservations to cancel.',13,10,'$'
    ERR_CAN_MODE DB '[ERR] Invalid choice. Enter 1 (Ticket ID) or 2 (Seat) only.',13,10,'$'
    ERR_VACANT_A DB '[ERR] Seat $'
    ERR_VACANT_B DB ' is already vacant [O]. Nothing to cancel.',13,10,'$'
    ERR_YN       DB '[ERR] Invalid input. Enter Y or N only.',13,10,'$'
    MSG_ABORTED  DB '[OK] Cancellation aborted. Reservation kept.',13,10,'$'
    OK_RES_A     DB '[OK] Seat $'
    OK_RES_B     DB ' reserved successfully.',13,10,'$'
    MSG_FOUND_A  DB 'Found: $'
    MSG_FOUND_B  DB ' | Seat: $'
    MSG_FOUND_C  DB ' | Fare Paid: PHP $'
    OK_CAN_A     DB '[OK] Reservation $'
    OK_CAN_B     DB ' cancelled. Refunded: PHP $'
    OK_CAN_C     DB '. Seat $'
    OK_CAN_D     DB ' is now [O].',13,10,'$'

    ;------------------------------ ticket card -------------------------------
    LBL_ID      DB 'Ticket ID      : $'
    LBL_NAME    DB 'Passenger Name : $'
    LBL_SEAT    DB 'Assigned Seat  : Row $'
    LBL_SEAT2   DB ' - Seat $'
    LBL_TIER    DB 'Ticket Tier    : $'
    LBL_PAID    DB 'AMOUNT PAID    : PHP $'
    LBL_PHP     DB 'PHP $'
    TIER1_TXT   DB 'Regular$'
    TIER2_TXT   DB 'Student/Senior (25% OFF)$'

    ;------------------------------- manifest ---------------------------------
    MF_HDR      DB ' Seat  Ticket ID   Passenger Name    Fare Paid',13,10,'$'
    MF_DASH     DB '----------------------------------------------',13,10,'$'
    MF_EQ       DB '==============================================',13,10,'$'
    MF_NONE     DB ' (No active reservations.)',13,10,'$'
    MF_MORE     DB ' -- Press any key for the next page --$'
    MF_SUM1     DB ' Reserved Seats    : $'
    MF_SUM2     DB ' Occupancy         : $'
    MF_SUM_REG  DB ' Regular Tickets   : $'
    MF_SUM_DSC  DB ' Discount Tickets  : $'
    MF_SUM_OFF  DB ' Total Discounts   : PHP $'
    MF_SUM_GRS  DB ' Gross Revenue     : PHP $'
    MF_SUM3     DB ' Total Net Revenue : PHP $'
    MF_OF20     DB ' / 20',13,10,'$'
    MSG_PCT     DB '%',13,10,'$'

    MSG_PAUSE   DB 13,10,'Press any key to return to the main menu...$'
    MSG_BYE     DB 'Thank you for using the 8086 Seat Reservation & Ticketing System.',13,10
                DB 'Program terminated. Goodbye!',13,10,'$'

;==============================================================================
;                                   CODE
;==============================================================================
.CODE

;------------------------------------------------------------------------------
;  main - program entry, menu loop and dispatcher
;------------------------------------------------------------------------------
main PROC
    mov  ax, @data
    mov  ds, ax                 ; DS -> data segment
    mov  es, ax                 ; ES = DS (needed by REP MOVSB / REP STOSB)
    cld                         ; DF = 0 : string instructions count upward

menu_loop:
    call CLEAR_SCREEN
    call SHOW_MENU
    mov  num_min, 1              ; valid menu choices are 1..6
    mov  num_max, 6
    mov  err_msg, offset ERR_MENU
    mov  dx, offset MSG_CHOICE
    call INPUT_NUM              ; AX = 1..6 (re-prompts until valid)

    cmp  ax, 1
    jne  mn_not1
    call DO_VIEW_MAP
    jmp  mn_wait
mn_not1:
    cmp  ax, 2
    jne  mn_not2
    call DO_RESERVE
    jmp  mn_wait
mn_not2:
    cmp  ax, 3
    jne  mn_not3
    call DO_CANCEL
    jmp  mn_wait
mn_not3:
    cmp  ax, 4
    jne  mn_not4
    call DO_SEARCH
    jmp  mn_wait
mn_not4:
    cmp  ax, 5
    jne  mn_exit                ; only 6 is left
    call DO_MANIFEST
mn_wait:
    call WAIT_KEY               ; let the user read the result, then redraw menu
    jmp  menu_loop

mn_exit:                        ; ---- choice 6 : clean exit to DOS ----
    call CLEAR_SCREEN
    SHOW MSG_BYE
    mov  ah, 4Ch                ; DOS: terminate program
    mov  al, 0                  ; return code 0
    int  21h
main ENDP

;==============================================================================
;                       LOW-LEVEL OUTPUT / SCREEN HELPERS
;==============================================================================

;---- CLEAR_SCREEN : blank the 80x25 screen and home the cursor ---------------
CLEAR_SCREEN PROC
    push ax
    push bx
    push cx
    push dx
    mov  ax, 0600h              ; AH=06 scroll up, AL=0 -> clear whole window
    mov  bh, 07h                ; attribute for blank lines: light gray on black
    mov  cx, 0000h              ; upper-left  : row 0,  col 0
    mov  dx, 184Fh              ; lower-right : row 24, col 79
    int  10h
    mov  ah, 02h                ; BIOS: set cursor position
    mov  bh, 0                  ; page 0
    mov  dx, 0000h              ; row 0, col 0
    int  10h
    pop  dx
    pop  cx
    pop  bx
    pop  ax
    ret
CLEAR_SCREEN ENDP

;---- PRINT_STR : DX = offset of '$'-terminated string ------------------------
PRINT_STR PROC
    push ax
    mov  ah, 09h
    int  21h
    pop  ax
    ret
PRINT_STR ENDP

;---- PUTCH : DL = character to print (all registers preserved) ---------------
PUTCH PROC
    push ax
    push dx
    mov  ah, 02h
    int  21h
    pop  dx
    pop  ax
    ret
PUTCH ENDP

;---- NEWLINE : print CR + LF -------------------------------------------------
NEWLINE PROC
    push dx
    mov  dl, 13
    call PUTCH
    mov  dl, 10
    call PUTCH
    pop  dx
    ret
NEWLINE ENDP

;---- SPACES : print CX spaces (CX = 0 prints nothing) ------------------------
SPACES PROC
    push cx
    push dx
    jcxz sp_done
    mov  dl, ' '
sp_loop:
    call PUTCH
    loop sp_loop
sp_done:
    pop  dx
    pop  cx
    ret
SPACES ENDP

;---- WAIT_KEY : "press any key" pause ---------------------------------------
WAIT_KEY PROC
    push ax
    SHOW MSG_PAUSE
    mov  ah, 07h                ; read a key, no echo
    int  21h
    cmp  al, 0                  ; extended key prefix (F1-F10, arrows, etc.)?
    je   wk_flush
    cmp  al, 0E0h               ; extended key prefix (E0h)?
    jne  wk_done
wk_flush:
    mov  ah, 07h                ; consume and discard second scan-code byte
    int  21h
wk_done:
    pop  ax
    ret
WAIT_KEY ENDP

;---- SHOW_MENU : draw the main menu ------------------------------------------
SHOW_MENU PROC
    SHOW LINE_DASH
    SHOW MENU_TITLE
    SHOW LINE_EQ
    SHOW MENU_ITEMS
    SHOW LINE_DASH
    ret
SHOW_MENU ENDP

;---- PRINT_UINT : AX = unsigned 16-bit number -> prints it in decimal --------
;      Repeated DIV by 10, remainders pushed (reverse order), then popped.
PRINT_UINT PROC
    push ax
    push bx
    push cx
    push dx
    mov  bx, 10                 ; divisor
    xor  cx, cx                 ; CX = digit count
pu_div:
    xor  dx, dx                 ; DX:AX / BX  (DX must be 0)
    div  bx                     ; AX = quotient, DX = remainder (digit)
    push dx
    inc  cx
    or   ax, ax                 ; quotient 0 ? -> no more digits
    jnz  pu_div
pu_out:
    pop  dx
    add  dl, '0'                ; digit -> ASCII
    call PUTCH
    loop pu_out
    pop  dx
    pop  cx
    pop  bx
    pop  ax
    ret
PRINT_UINT ENDP

;---- PRINT_SEAT_CODE : AX = Index 0..19 -> prints e.g. "B3" ------------------
PRINT_SEAT_CODE PROC
    push ax
    push bx
    push dx
    mov  bl, COLS_N
    div  bl                     ; AL = Row (Index/5), AH = Col (Index mod 5)
    mov  dl, 'A'
    add  dl, al                 ; row letter
    call PUTCH
    mov  dl, '1'
    add  dl, ah                 ; column digit (1-based)
    call PUTCH
    pop  dx
    pop  bx
    pop  ax
    ret
PRINT_SEAT_CODE ENDP

;---- PRINT_SEAT_LONG : AX = Index -> prints e.g. "B - Seat 3" ---------------
PRINT_SEAT_LONG PROC
    push ax
    push bx
    push dx
    mov  bl, COLS_N
    div  bl                     ; AL = Row, AH = Col
    mov  dl, 'A'
    add  dl, al
    call PUTCH                  ; row letter
    SHOW LBL_SEAT2              ; " - Seat "
    mov  dl, '1'
    add  dl, ah
    call PUTCH                  ; column digit
    pop  dx
    pop  bx
    pop  ax
    ret
PRINT_SEAT_LONG ENDP

;---- NAME_PTR : OUTPUT SI = &PASS_NAMES[cur_idx * 16] ------------------------
NAME_PTR PROC
    push ax
    push cx
    mov  ax, cur_idx
    mov  cl, 4
    shl  ax, cl                 ; Index * 16  (16-byte name slots)
    mov  si, offset PASS_NAMES
    add  si, ax
    pop  cx
    pop  ax
    ret
NAME_PTR ENDP

;---- PRINT_NAME : SI -> 16-byte slot ; prints chars until '$' (max 16) -------
PRINT_NAME PROC
    push cx
    push dx
    push si
    mov  cx, NAME_LEN
pn_loop:
    mov  dl, [si]
    cmp  dl, '$'                ; end-of-name marker
    je   pn_done
    call PUTCH
    inc  si
    loop pn_loop
pn_done:
    pop  si
    pop  dx
    pop  cx
    ret
PRINT_NAME ENDP

;---- PRINT_NAME_PAD : SI -> slot ; prints EXACTLY 16 chars ('$' -> space) ----
PRINT_NAME_PAD PROC
    push cx
    push dx
    push si
    mov  cx, NAME_LEN
pp_loop:
    mov  dl, [si]
    cmp  dl, '$'
    jne  pp_out
    mov  dl, ' '                ; pad short names so columns line up
pp_out:
    call PUTCH
    inc  si
    loop pp_loop
    pop  si
    pop  dx
    pop  cx
    ret
PRINT_NAME_PAD ENDP

;---- PRINT_TIER_NAME : AL = tier (1/2) -> prints its description -------------
PRINT_TIER_NAME PROC
    cmp  al, 2
    je   pt_two
    SHOW TIER1_TXT
    ret
pt_two:
    SHOW TIER2_TXT
    ret
PRINT_TIER_NAME ENDP

;==============================================================================
;                          INPUT + VALIDATION ROUTINES
;==============================================================================

;---- READ_LINE : read one line with INT 21h/0Ah into inbuf -------------------
;      inbuf[1] = number of characters typed, inbuf[2..] = the characters.
;      A 0 terminator is stored after the text. Cursor is moved to a new line.
READ_LINE PROC
    push ax
    push bx
    push dx
    mov  bx, offset inbuf
    mov  byte ptr [bx+1], 0     ; clear "previous length" (no template recall)
    mov  dx, bx
    mov  ah, 0Ah                ; DOS buffered keyboard input
    int  21h
    mov  al, [bx+1]             ; AL = characters typed
    xor  ah, ah
    add  bx, ax                 ; BX -> inbuf + len
    mov  byte ptr [bx+2], 0     ; overwrite the CR with a 0 terminator
    call NEWLINE
    pop  dx
    pop  bx
    pop  ax
    ret
READ_LINE ENDP

;---- PARSE_UINT : strict unsigned-integer check of inbuf --------------------
;      OUTPUT: CF = 0 -> valid, AX = value (0..9999)
;              CF = 1 -> INVALID  (AX undefined)
;      Rejects: empty line, more than 4 chars, any non-digit (this kills '-',
;      '+', '.', ',', spaces, letters), and a leading zero such as "07".
PARSE_UINT PROC
    push bx
    push cx
    push dx
    push si
    mov  si, offset inbuf
    mov  cl, [si+1]
    xor  ch, ch                 ; CX = length typed
    cmp  cx, 0
    je   pa_bad                 ; empty entry
    cmp  cx, 4
    ja   pa_bad                 ; too long (also prevents 16-bit overflow)
    add  si, 2                  ; SI -> first character
    cmp  cx, 1
    je   pa_start               ; a single digit may be '0' (range check later)
    cmp  byte ptr [si], '0'
    je   pa_bad                 ; leading zero on multi-digit entry
pa_start:
    xor  ax, ax                 ; AX = accumulated value
pa_next:
    mov  bl, [si]
    sub  bl, '0'                ; '0'..'9' -> 0..9 (others wrap to > 9)
    cmp  bl, 9
    ja   pa_bad                 ; not a digit
    mov  dx, 10
    mul  dx                     ; AX = AX * 10  (DX:AX, DX = 0 here)
    xor  bh, bh
    add  ax, bx                 ; + digit
    inc  si
    loop pa_next
    clc                         ; valid
    jmp  pa_done
pa_bad:
    stc                         ; invalid
pa_done:
    pop  si
    pop  dx
    pop  cx
    pop  bx
    ret
PARSE_UINT ENDP

;---- INPUT_NUM : prompt + read + validate a number --------------------------
;      IN : DX = prompt offset,  num_min / num_max = inclusive valid range
;      OUT: AX = valid number.  Loops (printing the error) until it is valid.
INPUT_NUM PROC
    push bx
    push dx
    mov  bx, dx                 ; BX = prompt, kept across retries
num_retry:
    mov  dx, bx
    call PRINT_STR              ; show prompt
    call READ_LINE
    call PARSE_UINT             ; CF = 1 -> not a clean unsigned integer
    jc   num_bad
    cmp  ax, num_min
    jb   num_bad                 ; below range
    cmp  ax, num_max
    ja   num_bad                 ; above range
    pop  dx
    pop  bx
    ret
num_bad:
    push dx
    mov  dx, err_msg
    call PRINT_STR
    pop  dx
    jmp  num_retry               ; ask again
INPUT_NUM ENDP

;---- INPUT_ROW : prompt + validate row letter --------------------------------
;      OUT: AL = 0..3  (A..D).  Accepts exactly one char A-D / a-d.
INPUT_ROW PROC
    push si
ir_retry:
    SHOW MSG_ROW
    call READ_LINE
    mov  si, offset inbuf
    cmp  byte ptr [si+1], 1
    jne  ir_bad                 ; must be exactly ONE character
    mov  al, [si+2]
    cmp  al, 'a'
    jb   ir_conv
    cmp  al, 'z'
    ja   ir_conv
    sub  al, 20h                ; lowercase -> uppercase
ir_conv:
    sub  al, 'A'                ; 'A'..'D' -> 0..3 (anything else wraps > 3)
    cmp  al, 3
    ja   ir_bad
    pop  si
    ret
ir_bad:
    SHOW ERR_ROW
    jmp  ir_retry
INPUT_ROW ENDP

;---- INPUT_NAME : prompt + validate passenger name -> name_tmp ---------------
;      Rules: 1..16 chars, first char a letter, others letter/space/./-/'
INPUT_NAME PROC
    push ax
    push cx
    push si
    push di
nm_retry:
    SHOW MSG_NAME
    call READ_LINE
    call CHECK_NAME             ; CF = 1 -> invalid
    jnc  nm_valid
    push dx
    mov  dx, err_msg
    call PRINT_STR
    pop  dx
    jmp  nm_retry
nm_valid:
    mov  di, offset name_tmp    ; blank the temp slot with '$'
    mov  cx, NAME_LEN
    mov  al, '$'
    rep  stosb
    mov  si, offset inbuf       ; copy the typed characters
    mov  cl, [si+1]
    xor  ch, ch
    add  si, 2
    mov  di, offset name_tmp
    rep  movsb
    pop  di
    pop  si
    pop  cx
    pop  ax
    ret
INPUT_NAME ENDP

;---- CHECK_NAME : validate the name in inbuf  (CF=1 invalid, CF=0 ok) --------
CHECK_NAME PROC
    push ax
    push cx
    push si
    mov  si, offset inbuf
    mov  cl, [si+1]
    xor  ch, ch                 ; CX = length typed
    cmp  cx, 0
    je   ck_emp                 ; empty
    cmp  cx, NAME_LEN
    ja   ck_len                 ; longer than 16
    add  si, 2
    mov  al, [si]
    or   al, 20h                ; fold A-Z onto a-z
    cmp  al, 'a'
    jb   ck_chr                 ; first char must be a letter
    cmp  al, 'z'
    ja   ck_chr
ck_scan:
    mov  al, [si]
    cmp  al, ' '
    je   ck_next
    cmp  al, '.'
    je   ck_next
    cmp  al, '-'
    je   ck_next
    cmp  al, 39                 ; apostrophe
    je   ck_next
    or   al, 20h                ; letters only from here on
    cmp  al, 'a'
    jb   ck_chr                 ; digits, symbols, control chars -> invalid
    cmp  al, 'z'
    ja   ck_chr
ck_next:
    inc  si
    loop ck_scan
    clc                         ; all characters acceptable
    jmp  ck_done
ck_emp:
    mov  err_msg, offset ERR_NAME_EMP
    jmp  ck_bad
ck_len:
    mov  err_msg, offset ERR_NAME_LEN
    jmp  ck_bad
ck_chr:
    mov  err_msg, offset ERR_NAME_CHR
ck_bad:
    stc
ck_done:
    pop  si
    pop  cx
    pop  ax
    ret
CHECK_NAME ENDP

;==============================================================================
;                          DATA-STRUCTURE SUBROUTINES
;==============================================================================

;---- FIND_TICKET : AX = Ticket ID --------------------------------------------
;      OUT: CF = 0 -> found, DI = Index (0..19);  CF = 1 -> not found
FIND_TICKET PROC
    push bx
    push cx
    xor  bx, bx                 ; BX = byte offset into the word array
    xor  di, di                 ; DI = Index being tested
    mov  cx, SEATS_N
ft_loop:
    cmp  SEAT_TICKETS[bx], ax
    je   ft_found
    add  bx, 2                  ; next word
    inc  di
    loop ft_loop
    stc                         ; scanned all 20 seats: no match
    jmp  ft_done
ft_found:
    clc
ft_done:
    pop  cx
    pop  bx
    ret
FIND_TICKET ENDP

;---- FARE_FOR_TIER : BL = tier  -> AX = fare ---------------------------------
;      Regular  : BASE_PRICE
;      Discount : BASE_PRICE - (BASE_PRICE / 4)   (25% off using a shift;
;                 the shift is "SHR reg,2" written with CL for strict 8086)
FARE_FOR_TIER PROC
    push cx
    push dx
    mov  ax, BASE_PRICE
    cmp  bl, 2
    jne  ff_done                ; tier 1 -> full price
    mov  dx, ax                 ; DX = base price
    mov  cl, 2
    shr  dx, cl                 ; DX = base / 4   (SHR by 2 = divide by 4)
    sub  ax, dx                 ; AX = base - base/4  (25% discount)
ff_done:
    pop  dx
    pop  cx
    ret
FARE_FOR_TIER ENDP

;---- MASK_SET / MASK_CLEAR : update ROW_MASKS for seat cur_idx ----------------
MASK_SET PROC
    push ax
    push bx
    push cx
    mov  ax, cur_idx
    mov  bl, COLS_N
    div  bl                     ; AL = Row, AH = Col
    mov  cl, ah                 ; CL = shift count = column
    mov  bl, al
    xor  bh, bh                 ; BX = Row
    mov  al, 1
    shl  al, cl                 ; AL = 1 << Col
    or   ROW_MASKS[bx], al      ; set the seat's bit
    pop  cx
    pop  bx
    pop  ax
    ret
MASK_SET ENDP

MASK_CLEAR PROC
    push ax
    push bx
    push cx
    mov  ax, cur_idx
    mov  bl, COLS_N
    div  bl                     ; AL = Row, AH = Col
    mov  cl, ah
    mov  bl, al
    xor  bh, bh                 ; BX = Row
    mov  al, 1
    shl  al, cl                 ; AL = 1 << Col
    not  al                     ; AL = every bit EXCEPT this seat
    and  ROW_MASKS[bx], al      ; clear the seat's bit
    pop  cx
    pop  bx
    pop  ax
    ret
MASK_CLEAR ENDP

;---- PRINT_TICKET_CARD : prints the details of seat cur_idx -------------------
;      Ticket ID / Name / Seat / Tier, a dashed line, AMOUNT PAID, a === line
PRINT_TICKET_CARD PROC
    push ax
    push bx
    push si
    push di
    mov  bx, cur_idx
    shl  bx, 1                  ; BX = Index * 2 (word arrays)
    SHOW LBL_ID
    mov  ax, SEAT_TICKETS[bx]
    call PRINT_UINT
    call NEWLINE
    SHOW LBL_NAME
    call NAME_PTR               ; SI -> name slot
    call PRINT_NAME
    call NEWLINE
    SHOW LBL_SEAT
    mov  ax, cur_idx
    call PRINT_SEAT_LONG
    call NEWLINE
    SHOW LBL_TIER
    mov  di, cur_idx
    mov  al, SEAT_TIER[di]
    call PRINT_TIER_NAME
    call NEWLINE
    SHOW LINE_DASH
    SHOW LBL_PAID
    mov  ax, SEAT_FARE[bx]
    call PRINT_UINT
    call NEWLINE
    SHOW LINE_EQ
    pop  di
    pop  si
    pop  bx
    pop  ax
    ret
PRINT_TICKET_CARD ENDP

;==============================================================================
;                              MENU OPERATIONS
;==============================================================================

;------------------------------------------------------------------------------
;  [1] DO_VIEW_MAP : live 4 x 5 seat grid drawn from the ROW_MASKS bitmasks
;------------------------------------------------------------------------------
DO_VIEW_MAP PROC
    call CLEAR_SCREEN
    SHOW LINE_EQ
    SHOW MAP_TITLE
    SHOW LINE_EQ
    SHOW MAP_COLHDR
    SHOW MAP_BORDER
    xor  bx, bx                 ; BX = row 0..3
vm_row:
    SHOW MAP_ROWPRE
    mov  dl, 'A'
    add  dl, bl                 ; row letter A..D
    call PUTCH
    SHOW MAP_ROWPOST
    mov  al, ROW_MASKS[bx]      ; AL = bitmask of this row (bit0 = column 1)
    mov  cx, COLS_N             ; 5 cells per row
vm_cell:
    mov  dx, offset CELL_O      ; assume vacant   (DX = string pointer)
    shr  al, 1                  ; shift next seat bit into CF (AL = mask)
    jnc  vm_draw                ; CF = 0 -> vacant
    mov  dx, offset CELL_X      ; CF = 1 -> reserved
vm_draw:
    call PRINT_STR              ; PRINT_STR preserves AX, so the mask survives
    loop vm_cell
    call NEWLINE
    inc  bx
    cmp  bx, ROWS_N
    jb   vm_row
    SHOW MAP_BORDER
    SHOW MAP_LEGEND
    SHOW MSG_AVAIL
    mov  ax, SEATS_N
    sub  ax, RESERVED_COUNT     ; vacant = 20 - reserved
    call PRINT_UINT
    SHOW MSG_RESV
    mov  ax, RESERVED_COUNT
    call PRINT_UINT
    call NEWLINE
    SHOW LINE_EQ
    ret
DO_VIEW_MAP ENDP

;------------------------------------------------------------------------------
;  [2] DO_RESERVE : reserve a seat and print the boarding pass
;------------------------------------------------------------------------------
DO_RESERVE PROC
    call CLEAR_SCREEN
    SHOW LINE_EQ
    SHOW RES_TITLE
    SHOW LINE_EQ

    mov  ax, RESERVED_COUNT     ; ---- 1) sold-out check: RESERVED_COUNT < 20 ----
    cmp  ax, SEATS_N
    jb   rs_room
    SHOW ERR_SOLDOUT
    ret
rs_room:
    call INPUT_ROW              ; ---- 2) row letter -> AL = 0..3 ----
    mov  cur_row, al
    mov  num_min, 1              ; ---- 3) column 1..5 ----
    mov  num_max, COLS_N
    mov  err_msg, offset ERR_COL
    mov  dx, offset MSG_COL
    call INPUT_NUM              ; AX = 1..5
    dec  al                     ; AL = 0..4 (0-based column)
    mov  cur_col, al

    mov  al, cur_row            ; ---- 4) Index = (Row * 5) + Col ----
    mov  bl, COLS_N
    mul  bl                     ; AX = Row * 5
    add  al, cur_col            ; + Col  (max 19: no carry into AH)
    xor  ah, ah
    mov  cur_idx, ax

    mov  di, ax                 ; ---- 5) double-booking check ----
    shl  di, 1                  ; DI = Index * 2
    mov  ax, SEAT_TICKETS[di]
    or   ax, ax                 ; 0 = vacant
    jz   rs_free
    SHOW ERR_TAKEN_A
    mov  ax, cur_idx
    call PRINT_SEAT_CODE
    SHOW ERR_TAKEN_B
    ret
rs_free:
rs_ask_id:                      ; ---- 6) Ticket ID 1001-9999, must be unique ----
    mov  num_min, ID_MIN
    mov  num_max, ID_MAX
    mov  err_msg, offset ERR_ID
    mov  dx, offset MSG_ID
    call INPUT_NUM
    mov  cur_id, ax
    call FIND_TICKET            ; CF = 1 -> not used yet
    jc   rs_id_ok
    SHOW ERR_DUPID
    jmp  rs_ask_id
rs_id_ok:
    call INPUT_NAME             ; ---- 7) passenger name -> name_tmp ----

    SHOW MSG_TIER_A             ; ---- 8) ticket tier with live prices ----
    mov  bl, 1
    call FARE_FOR_TIER
    call PRINT_UINT             ; regular fare
    SHOW MSG_TIER_B
    mov  bl, 2
    call FARE_FOR_TIER
    call PRINT_UINT             ; discounted fare
    SHOW MSG_TIER_C
    mov  num_min, 1
    mov  num_max, 2
    mov  err_msg, offset ERR_TIER
    mov  dx, offset MSG_TIER
    call INPUT_NUM
    mov  cur_tier, al

    mov  bl, cur_tier           ; ---- 9) compute fare ----
    call FARE_FOR_TIER
    mov  cur_fare, ax

    mov  di, cur_idx            ; ---- 10) commit the reservation ----
    shl  di, 1                  ; word offset
    mov  ax, cur_id
    mov  SEAT_TICKETS[di], ax   ; seat becomes [X]
    mov  ax, cur_fare
    mov  SEAT_FARE[di], ax
    mov  di, cur_idx            ; byte offset
    mov  al, cur_tier
    mov  SEAT_TIER[di], al
    call NAME_PTR               ; SI = destination slot
    mov  di, si
    mov  si, offset name_tmp
    mov  cx, NAME_LEN
    rep  movsb                  ; copy 16-byte name into PASS_NAMES
    call MASK_SET               ; row bitmask bit = 1
    mov  ax, cur_fare
    add  TOTAL_REVENUE, ax      ; add fare to revenue
    inc  RESERVED_COUNT

    call NEWLINE                ; ---- 11) boarding pass ----
    SHOW LINE_DASH
    SHOW PASS_TITLE
    SHOW LINE_DASH
    call PRINT_TICKET_CARD
    SHOW OK_RES_A
    mov  ax, cur_idx
    call PRINT_SEAT_CODE
    SHOW OK_RES_B
    ret
DO_RESERVE ENDP

;------------------------------------------------------------------------------
;  [3] DO_CANCEL : cancel a reservation (by Ticket ID or Seat) and refund fare
;------------------------------------------------------------------------------
DO_CANCEL PROC
    call CLEAR_SCREEN
    SHOW LINE_EQ
    SHOW CAN_TITLE
    SHOW LINE_EQ

    cmp  RESERVED_COUNT, 0      ; ---- A) early exit when nothing is booked ----
    jne  cn_has_res
    SHOW ERR_NO_RES
    ret
cn_has_res:
    mov  num_min, 1             ; ---- B) cancel mode: [1] ID / [2] Seat ----
    mov  num_max, 2
    mov  err_msg, offset ERR_CAN_MODE
    mov  dx, offset MSG_CAN_MODE
    call INPUT_NUM              ; AX = 1 or 2
    cmp  ax, 1
    jne  cn_by_seat

    mov  num_min, ID_MIN        ; ---- mode 1: cancel by Ticket ID ----
    mov  num_max, ID_MAX
    mov  err_msg, offset ERR_ID
    mov  dx, offset MSG_CAN_ID
    call INPUT_NUM
    mov  cur_id, ax
    call FIND_TICKET            ; CF = 0 -> DI = Index
    jnc  cn_id_ok
    SHOW ERR_NOTFOUND
    ret
cn_id_ok:
    mov  cur_idx, di
    jmp  cn_found

cn_by_seat:                     ; ---- mode 2: cancel by Seat (Row/Col) ----
    call INPUT_ROW              ; AL = 0..3
    mov  cur_row, al
    mov  num_min, 1
    mov  num_max, COLS_N
    mov  err_msg, offset ERR_COL
    mov  dx, offset MSG_COL
    call INPUT_NUM              ; AX = 1..5
    dec  al                     ; AL = 0..4 (0-based column)
    mov  cur_col, al

    mov  al, cur_row            ; Index = (Row * 5) + Col
    mov  bl, COLS_N
    mul  bl                     ; AX = Row * 5
    add  al, cur_col            ; + Col (max 19: no carry into AH)
    xor  ah, ah
    mov  cur_idx, ax

    mov  bx, ax
    shl  bx, 1                  ; BX = Index * 2
    mov  ax, SEAT_TICKETS[bx]
    or   ax, ax                 ; 0 = vacant
    jnz  cn_seat_ok
    SHOW ERR_VACANT_A
    mov  ax, cur_idx
    call PRINT_SEAT_CODE
    SHOW ERR_VACANT_B
    ret
cn_seat_ok:
    mov  cur_id, ax             ; save Ticket ID for confirmation message

cn_found:                       ; ---- C) display found reservation ----
    mov  bx, cur_idx
    shl  bx, 1                  ; BX = Index * 2

    SHOW MSG_FOUND_A            ; "Found: <name> | Seat: B3 | Fare Paid: PHP 400"
    call NAME_PTR
    call PRINT_NAME
    SHOW MSG_FOUND_B
    mov  ax, cur_idx
    call PRINT_SEAT_CODE
    SHOW MSG_FOUND_C
    mov  ax, SEAT_FARE[bx]
    mov  cur_fare, ax           ; remember the exact fare for the refund
    call PRINT_UINT
    call NEWLINE

cn_confirm:                     ; ---- D) Y/N confirmation ----
    SHOW MSG_CONFIRM
    call READ_LINE
    mov  si, offset inbuf
    cmp  byte ptr [si+1], 1
    jne  cn_yn_bad              ; must be exactly ONE character
    mov  al, [si+2]
    cmp  al, 'a'
    jb   cn_yn_chk
    cmp  al, 'z'
    ja   cn_yn_chk
    sub  al, 20h                ; lowercase -> uppercase
cn_yn_chk:
    cmp  al, 'Y'
    je   cn_do_cancel
    cmp  al, 'N'
    je   cn_abort
cn_yn_bad:
    SHOW ERR_YN
    jmp  cn_confirm
cn_abort:
    SHOW MSG_ABORTED
    ret

cn_do_cancel:
    mov  bx, cur_idx            ; BX = Index * 2
    shl  bx, 1
    mov  ax, cur_fare
    sub  TOTAL_REVENUE, ax      ; deduct the refunded fare
    xor  ax, ax
    mov  SEAT_TICKETS[bx], ax   ; SEAT_TICKETS[idx] = 0  -> seat is [O] again
    mov  SEAT_FARE[bx], ax
    mov  di, cur_idx
    mov  SEAT_TIER[di], al      ; tier = 0 (AL = 0)
    call NAME_PTR               ; wipe the name slot with '$'
    mov  di, si
    mov  cx, NAME_LEN
    mov  al, '$'
    rep  stosb
    call MASK_CLEAR             ; row bitmask bit = 0
    dec  RESERVED_COUNT

    SHOW OK_CAN_A
    mov  ax, cur_id
    call PRINT_UINT
    SHOW OK_CAN_B
    mov  ax, cur_fare
    call PRINT_UINT
    SHOW OK_CAN_C
    mov  ax, cur_idx
    call PRINT_SEAT_CODE
    SHOW OK_CAN_D
    ret
DO_CANCEL ENDP

;------------------------------------------------------------------------------
;  [4] DO_SEARCH : look up a reservation by Ticket ID
;------------------------------------------------------------------------------
DO_SEARCH PROC
    call CLEAR_SCREEN
    SHOW LINE_EQ
    SHOW SRC_TITLE
    SHOW LINE_EQ
    mov  num_min, ID_MIN
    mov  num_max, ID_MAX
    mov  err_msg, offset ERR_ID
    mov  dx, offset MSG_ID
    call INPUT_NUM
    call FIND_TICKET
    jnc  sr_found
    SHOW ERR_NOTFOUND
    ret
sr_found:
    mov  cur_idx, di
    call NEWLINE
    SHOW LINE_DASH
    SHOW DTL_TITLE
    SHOW LINE_DASH
    call PRINT_TICKET_CARD
    ret
DO_SEARCH ENDP

;------------------------------------------------------------------------------
;  [5] DO_MANIFEST : table of all reserved seats + occupancy % + net revenue
;------------------------------------------------------------------------------
MANIFEST_BANNER PROC            ; banner + column header (repeated on each page)
    call CLEAR_SCREEN
    SHOW MF_EQ
    SHOW MAN_TITLE
    SHOW MF_EQ
    SHOW MF_HDR
    SHOW MF_DASH
    ret
MANIFEST_BANNER ENDP

PRINT_MANIFEST_ROW PROC         ; prints the row for seat cur_idx
    push ax
    push bx
    push cx
    push si
    mov  cx, 1
    call SPACES
    mov  ax, cur_idx
    call PRINT_SEAT_CODE        ; Seat code A1..D5
    mov  cx, 4
    call SPACES
    mov  bx, cur_idx
    shl  bx, 1
    mov  ax, SEAT_TICKETS[bx]
    call PRINT_UINT             ; Ticket ID (always 4 digits)
    mov  cx, 8
    call SPACES
    call NAME_PTR
    call PRINT_NAME_PAD         ; name padded to 16
    mov  cx, 2
    call SPACES
    SHOW LBL_PHP                ; "PHP "
    mov  bx, cur_idx
    shl  bx, 1
    mov  ax, SEAT_FARE[bx]
    call PRINT_UINT             ; Fare paid
    call NEWLINE
    pop  si
    pop  cx
    pop  bx
    pop  ax
    ret
PRINT_MANIFEST_ROW ENDP

MANIFEST_PAGE_CHECK PROC        ; after a full page, pause and start a new one
    push ax
    cmp  page_cnt, MF_PAGE
    jb   mp_done                ; page not full yet
    mov  ax, shown_cnt
    cmp  ax, RESERVED_COUNT
    jae  mp_done                ; nothing left to show: no extra page
    SHOW MF_MORE
    mov  ah, 07h                ; read a key, no echo
    int  21h                    ; wait for a key
    cmp  al, 0                  ; extended key prefix (F1-F10, arrows, etc.)?
    je   mp_flush
    cmp  al, 0E0h               ; extended key prefix (E0h)?
    jne  mp_after_key
mp_flush:
    mov  ah, 07h                ; consume and discard second scan-code byte
    int  21h
mp_after_key:
    call MANIFEST_BANNER        ; fresh screen with the header again
    mov  page_cnt, 0
mp_done:
    pop  ax
    ret
MANIFEST_PAGE_CHECK ENDP

DO_MANIFEST PROC
    call MANIFEST_BANNER
    xor  ax, ax
    mov  shown_cnt, ax
    mov  cur_idx, ax            ; cur_idx = loop variable 0..19
    mov  page_cnt, al
    mov  reg_cnt, ax
    mov  disc_cnt, ax
    mov  ax, RESERVED_COUNT
    or   ax, ax
    jnz  mf_scan
    SHOW MF_NONE                ; nothing reserved yet
    jmp  mf_summary
mf_scan:
    mov  bx, cur_idx
    shl  bx, 1
    mov  ax, SEAT_TICKETS[bx]
    or   ax, ax
    jz   mf_next                ; vacant seat -> skip
    mov  bx, cur_idx
    mov  al, SEAT_TIER[bx]
    cmp  al, 1
    jne  mf_chk_dsc
    inc  reg_cnt
    jmp  mf_show_row
mf_chk_dsc:
    cmp  al, 2
    jne  mf_show_row
    inc  disc_cnt
mf_show_row:
    call PRINT_MANIFEST_ROW
    inc  shown_cnt
    inc  page_cnt
    call MANIFEST_PAGE_CHECK
mf_next:
    inc  cur_idx
    cmp  cur_idx, SEATS_N
    jb   mf_scan
mf_summary:
    SHOW MF_DASH
    SHOW MF_SUM1
    mov  ax, RESERVED_COUNT
    call PRINT_UINT
    SHOW MF_OF20
    SHOW MF_SUM2                ; Occupancy % = Reserved * 100 / 20
    mov  ax, RESERVED_COUNT
    mov  bx, 100
    mul  bx                     ; DX:AX = Reserved * 100
    mov  bx, SEATS_N
    div  bx                     ; AX = percentage
    call PRINT_UINT
    SHOW MSG_PCT
    SHOW MF_SUM_REG
    mov  ax, reg_cnt
    call PRINT_UINT
    call NEWLINE
    SHOW MF_SUM_DSC
    mov  ax, disc_cnt
    call PRINT_UINT
    call NEWLINE
    SHOW MF_SUM_OFF             ; Total Discounts = disc_cnt * (BASE_PRICE / 4)
    mov  ax, BASE_PRICE
    mov  dx, ax
    mov  cl, 2
    shr  dx, cl                 ; DX = BASE_PRICE / 4 (discount per ticket)
    mov  ax, disc_cnt
    mul  dx                     ; DX:AX = disc_cnt * (BASE_PRICE / 4)
    call PRINT_UINT
    call NEWLINE
    SHOW MF_SUM_GRS             ; Gross Revenue = RESERVED_COUNT * BASE_PRICE
    mov  ax, RESERVED_COUNT
    mov  bx, BASE_PRICE
    mul  bx                     ; DX:AX = RESERVED_COUNT * BASE_PRICE
    call PRINT_UINT
    call NEWLINE
    SHOW MF_SUM3
    mov  ax, TOTAL_REVENUE
    call PRINT_UINT
    call NEWLINE
    SHOW MF_EQ
    ret
DO_MANIFEST ENDP

END main
