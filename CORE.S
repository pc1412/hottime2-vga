
# 허큘리스 화면을 VGA로 옮기는 16비트 코어. 모든 내부 주소는 별도 세그먼트의 0100h 기준이다.
.intel_syntax noprefix
.code16
.text
.org 0x100
start:
    jmp install

# 이전 영상 및 타이머 처리기의 먼 포인터. enabled는 가로채기, active는 화면 변환, valid는 비교 버퍼 유효 여부다.
old10: .word 0,0
old1c: .word 0,0
equip: .byte 0
enabled: .byte 1
active: .byte 0
valid: .byte 0
row: .word 0
buildplane: .byte 4

# 게임 전용 INT 10h 확장. AX=F9A8h는 패 연결선을 약 3~4 BIOS 틱 동안 표시한다.
video_hook:
    cmp ax,0xf9a8
    jne other_api
    push ds
    push bx
    mov ax,0x40
    mov ds,ax
    mov bx,[0x6c]
    sti

# 인터럽트가 올 때까지 대기한 뒤 0040:006Ch의 하위 워드 차이를 비교한다. 복귀 AX=0은 게임 루프가 사용한다.
wait_link:
    hlt
    mov ax,[0x6c]
    sub ax,bx
    cmp ax,4
    jb wait_link
    pop bx
    pop ds
    xor ax,ax
    iret

# AX=F9A7h는 주사위와 사다리용이다. 다음 BIOS 틱까지 기다려 짧은 그림이 표시될 기회를 준다.
other_api:
    cmp ax,0xf9a7
    jne normal_video
    push ds
    push bx
    mov ax,0x40
    mov ds,ax
    mov bx,[0x6c]
    sti
wait_display:
    hlt
    cmp bx,[0x6c]
    je wait_display
    pop bx
    pop ds
    iret

# F9A5h는 화면 사본 조회, F9A6h는 호환용 복구 요청이다. 나머지는 BIOS 호출을 판별한다.
normal_video:
    cmp ax,0xf9a5
    je snapshot_api
    cmp ax,0xf9a6
    je restore_api
    cmp byte ptr cs:[enabled-start+0x100],1
    jne chain10
    cmp ah,0x1b
    jne check_ega
    xor al,al
    iret

# EGA 정보 요청은 BL을 유지해 구형 어댑터로 인식하게 한다.
check_ega:
    cmp ah,0x12
    jne check_mode
    cmp bl,0x10
    jne check_mode
    iret

# AH=00h 모드 설정만 검사한다. 03h는 흑백 텍스트로, 08h와 88h는 허큘리스 그래픽으로 처리한다.
check_mode:
    cmp ah,0
    jne chain10
    cmp al,3
    jne nextmode
    mov al,7
nextmode:
    cmp al,8
    je hgc_mode
    cmp al,0x88
    je hgc_mode
    mov byte ptr cs:[active-start+0x100],0

# 처리하지 않은 요청은 기존 처리기로 넘긴다. 원래의 인터럽트 복귀 프레임을 그대로 사용한다.
chain10:
    ljmp [cs:old10-start+0x100]

# 유효한 경우 ES:BX와 길이 CX=32768을 반환한다. 원본 형식의 한 페이지이며 VGA 출력 사본은 아니다.
snapshot_api:
    xor ax,ax
    cmp byte ptr cs:[valid-start+0x100],1
    jne snapshot_done
    push cs
    pop es
    mov bx,snapshot-start+0x100
    mov cx,32768
    mov ax,0x48a5
snapshot_done:
    iret

# 구형 진단용 해제 경로. 현재 벡터가 여전히 이 코어를 가리키는 경우에만 직접 해제한다.
restore_api:
    mov byte ptr cs:[active-start+0x100],0
    mov byte ptr cs:[enabled-start+0x100],0
    push ds
    push es
    pusha
    xor ax,ax
    mov es,ax
    mov al,byte ptr cs:[equip-start+0x100]
    mov byte ptr es:[0x410],al

    mov ax,cs
    cmp word ptr es:[0x72],ax
    jne restore_video
    cmp word ptr es:[0x70],tick_hook-start+0x100
    jne restore_video
    mov ax,word ptr cs:[old1c-start+0x100]
    mov word ptr es:[0x70],ax
    mov ax,word ptr cs:[old1c-start+0x102]
    mov word ptr es:[0x72],ax
restore_video:
    mov ax,cs
    cmp word ptr es:[0x42],ax
    jne restore_mode
    cmp word ptr es:[0x40],video_hook-start+0x100
    jne restore_mode


    mov ax,word ptr cs:[old10-start+0x102]
    mov ds,ax
    cmp word ptr cs:[old10-start+0x100],0x103
    jne restore_prev
    cmp word ptr [0x103],0x0655
    jne restore_prev
    cmp word ptr [0x105],0x571e
    jne restore_prev
    mov ax,word ptr [0x190]
    mov word ptr es:[0x40],ax
    mov ax,word ptr [0x192]
    mov word ptr es:[0x42],ax
    jmp restore_mode
restore_prev:
    mov ax,word ptr cs:[old10-start+0x100]
    mov word ptr es:[0x40],ax
    mov ax,word ptr cs:[old10-start+0x102]
    mov word ptr es:[0x42],ax

# BIOS 텍스트 모드로 전환한다. 일반 게임 종료는 부모의 cleanup에서 별도로 처리한다.
restore_mode:
    mov ax,3
    int 0x10
    popa
    pop es
    pop ds
    mov ax,0x48a6
    iret

# 먼저 VGA 11h(640×480)를 설정한 뒤 AD에 원래 허큘리스 모드 요청을 전달한다.
hgc_mode:
    mov byte ptr cs:[valid-start+0x100],0
    mov byte ptr cs:[active-start+0x100],0
    pusha
    push ds
    push es
    mov ax,0x11
    pushf
    lcall [cs:old10-start+0x100]
    call vga_config
    pop es
    pop ds
    popa
    pushf
    lcall [cs:old10-start+0x100]
    push ax
    push dx
    call reset_origin
    pop dx
    pop ax
    mov word ptr cs:[row-start+0x100],0
    mov byte ptr cs:[buildplane-start+0x100],4
    mov byte ptr cs:[active-start+0x100],1
    iret

# 순차 주소 방식으로 설정한다. 게임은 평면 1에 쓰고 변환기는 평면 0에 그린다. GC 06h는 A0000h~BFFFFh 창을 선택한다.
vga_config:
    mov dx,0x3c4
    mov ax,0x0604
    out dx,ax
    mov ax,0x0202
    out dx,ax
    mov dx,0x3ce
    mov ax,0x0001
    out dx,ax
    mov ax,0x0003
    out dx,ax
    mov ax,0x0104
    out dx,ax
    mov ax,0x0005
    out dx,ax
    mov ax,0x0106
    out dx,ax
    mov ax,0xff08
    out dx,ax
    mov dx,0x3da
    in al,dx
    mov dx,0x3c0
    xor cx,cx

# 속성 팔레트의 홀짝으로 흑백을 구분한다. 첫 변환이 끝날 때까지 화면 출력을 막는다.
pal:
    mov al,cl
    out dx,al
    and al,1
    out dx,al
    inc cx
    cmp cx,16
    jb pal
    mov al,0x12
    out dx,al
    mov al,15
    out dx,al
    xor al,al
    out dx,al
    mov dx,0x3c8
    xor al,al
    out dx,al
    inc dx
    xor cx,cx

# DAC의 R,G,B를 모두 0 또는 63으로 기록한다.
dac:
    mov al,cl
    and al,1
    neg al
    and al,63
    out dx,al
    out dx,al
    out dx,al
    inc cx
    cmp cx,256
    jb dac
    ret

# Misc Output 비트 0으로 CRTC 포트를 선택한다. 시작 주소 상하위(0Ch,0Dh)를 0으로 쓰고 이전 인덱스를 복구한다.
reset_origin:
    mov dx,0x3cc
    in al,dx
    mov dx,0x3d4
    test al,1
    jnz color_crtc
    mov dx,0x3b4
color_crtc:
    in al,dx
    push ax
    mov ax,0x000c
    out dx,ax
    inc ax
    out dx,ax
    pop ax
    out dx,al
    ret

# 기존 INT 1Ch를 먼저 호출한다. 활성 상태에서만 갱신하며 인터럽트 안에서 DOS 함수를 호출하지 않는다.
tick_hook:
    pushf
    lcall [cs:old1c-start+0x100]
    cmp byte ptr cs:[active-start+0x100],1
    jne tick_done
    pusha
    push ds
    push es
    cld
    mov ax,0x40
    mov ds,ax
    mov ax,0xb000
    test byte ptr [0x62],1
    jz page_ok
    mov ax,0xb800

# BIOS 0040:0062h의 페이지 비트에 따라 DS=B000h 또는 B800h. ES는 코어 사본을 가리킨다.
page_ok:
    mov ds,ax
    push cs
    pop es
    xor si,si
    mov di,snapshot-start+0x100
    mov dx,0x3ce
    mov ax,0x0104
    out dx,ax
    mov dx,0x3c4
    mov ax,0x0102
    out dx,ax
    call reset_origin
    mov bp,rows-start+0x100

# 한 줄 90바이트(720비트)를 45워드로 비교한다. 이전과 동일한 줄은 쓰지 않는다.
scan:
    mov si,word ptr cs:[bp]
    mov di,si
    add di,snapshot-start+0x100
    cmp byte ptr cs:[valid-start+0x100],0
    je redraw
    mov cx,45
    repe cmpsw
    je skip_row
    mov si,word ptr cs:[bp]
    mov di,si
    add di,snapshot-start+0x100

# 바뀐 행을 사본에 저장하고 목적지를 A000h의 VGA 평면 0으로 바꾼다.
redraw:
    mov cx,45
    rep movsw
    push ds
    push es
    push cs
    pop ds
    mov ax,0xa000
    mov es,ax
    mov di,word ptr cs:[bp+2]

# 목적지 한 줄은 80바이트다. 다음 행의 시작 주소까지 같은 원본 행을 반복해 세로를 확대한다.
paint:
    mov si,word ptr cs:[bp]
    add si,snapshot-start+0x100
    mov dl,80
    mov cl,7

# 인접 바이트를 상위 비트부터 정렬해 9비트를 꺼낸다. 9비트씩 80번 처리하면 720픽셀이다.
next_byte:
    mov ax,[si]
    xchg al,ah
    shr ax,cl
    and ax,0x1ff
    mov bx,ax

    test ax,0x10
    jnz keep
    and bx,0xfff7

# 가운데 비트를 제외하고 상위 4비트와 하위 4비트를 결합한다. 직전 분기에서 가운데가 검으면 이웃도 검게 해 가는 획을 보존한다.
keep:
    and ax,0x1e0
    shr ax,1
    and bx,0xf
    or ax,bx
    stosb
    inc si
    dec cl
    jns same_group
    mov cl,7
    inc si

# 8회 출력마다 원본을 한 바이트 더 전진한다. 입력 9바이트가 출력 8바이트가 된다.
same_group:
    dec dl
    jnz next_byte
    cmp di,word ptr cs:[bp+6]
    jb paint
    pop es
    pop ds

# 표 한 항목은 두 워드다. 첫 프레임 완료 후 시작 주소를 재설정하고 속성 제어기 출력을 켠다.
skip_row:
    add bp,4
    cmp bp,rows_end-start+0x100
    jb scan
    cmp byte ptr cs:[valid-start+0x100],0
    jne restore_write
    call reset_origin
    mov dx,0x3da
    in al,dx
    mov dx,0x3c0
    mov al,0x20
    out dx,al
    mov byte ptr cs:[valid-start+0x100],1

# 게임이 다시 평면 1에 읽고 쓸 수 있도록 복구한 다음 레지스터를 되돌린다.
restore_write:
    mov dx,0x3c4
    mov ax,0x0202
    out dx,ax
    mov dx,0x3ce
    mov ax,0x0104
    out dx,ax
    pop es
    pop ds
    popa
tick_done:
    iret

# 348행의 (허큘리스 오프셋, VGA 오프셋) 표. 원본은 (y mod 4)×8192 + (y div 4)×90, 출력은 반올림한 y×480/348에 80을 곱한다.
rows:
    .word 0,0
    .word 8192,80
    .word 16384,240
    .word 24576,320
    .word 90,480
    .word 8282,560
    .word 16474,640
    .word 24666,800
    .word 180,880
    .word 8372,960
    .word 16564,1120
    .word 24756,1200
    .word 270,1360
    .word 8462,1440
    .word 16654,1520
    .word 24846,1680
    .word 360,1760
    .word 8552,1840
    .word 16744,2000
    .word 24936,2080
    .word 450,2240
    .word 8642,2320
    .word 16834,2400
    .word 25026,2560
    .word 540,2640
    .word 8732,2720
    .word 16924,2880
    .word 25116,2960
    .word 630,3120
    .word 8822,3200
    .word 17014,3280
    .word 25206,3440
    .word 720,3520
    .word 8912,3680
    .word 17104,3760
    .word 25296,3840
    .word 810,4000
    .word 9002,4080
    .word 17194,4160
    .word 25386,4320
    .word 900,4400
    .word 9092,4560
    .word 17284,4640
    .word 25476,4720
    .word 990,4880
    .word 9182,4960
    .word 17374,5040
    .word 25566,5200
    .word 1080,5280
    .word 9272,5440
    .word 17464,5520
    .word 25656,5600
    .word 1170,5760
    .word 9362,5840
    .word 17554,5920
    .word 25746,6080
    .word 1260,6160
    .word 9452,6320
    .word 17644,6400
    .word 25836,6480
    .word 1350,6640
    .word 9542,6720
    .word 17734,6880
    .word 25926,6960
    .word 1440,7040
    .word 9632,7200
    .word 17824,7280
    .word 26016,7360
    .word 1530,7520
    .word 9722,7600
    .word 17914,7760
    .word 26106,7840
    .word 1620,7920
    .word 9812,8080
    .word 18004,8160
    .word 26196,8240
    .word 1710,8400
    .word 9902,8480
    .word 18094,8640
    .word 26286,8720
    .word 1800,8800
    .word 9992,8960
    .word 18184,9040
    .word 26376,9120
    .word 1890,9280
    .word 10082,9360
    .word 18274,9520
    .word 26466,9600
    .word 1980,9680
    .word 10172,9840
    .word 18364,9920
    .word 26556,10080
    .word 2070,10160
    .word 10262,10240
    .word 18454,10400
    .word 26646,10480
    .word 2160,10560
    .word 10352,10720
    .word 18544,10800
    .word 26736,10960
    .word 2250,11040
    .word 10442,11120
    .word 18634,11280
    .word 26826,11360
    .word 2340,11440
    .word 10532,11600
    .word 18724,11680
    .word 26916,11840
    .word 2430,11920
    .word 10622,12000
    .word 18814,12160
    .word 27006,12240
    .word 2520,12320
    .word 10712,12480
    .word 18904,12560
    .word 27096,12720
    .word 2610,12800
    .word 10802,12880
    .word 18994,13040
    .word 27186,13120
    .word 2700,13280
    .word 10892,13360
    .word 19084,13440
    .word 27276,13600
    .word 2790,13680
    .word 10982,13760
    .word 19174,13920
    .word 27366,14000
    .word 2880,14160
    .word 11072,14240
    .word 19264,14320
    .word 27456,14480
    .word 2970,14560
    .word 11162,14640
    .word 19354,14800
    .word 27546,14880
    .word 3060,15040
    .word 11252,15120
    .word 19444,15200
    .word 27636,15360
    .word 3150,15440
    .word 11342,15520
    .word 19534,15680
    .word 27726,15760
    .word 3240,15920
    .word 11432,16000
    .word 19624,16080
    .word 27816,16240
    .word 3330,16320
    .word 11522,16480
    .word 19714,16560
    .word 27906,16640
    .word 3420,16800
    .word 11612,16880
    .word 19804,16960
    .word 27996,17120
    .word 3510,17200
    .word 11702,17360
    .word 19894,17440
    .word 28086,17520
    .word 3600,17680
    .word 11792,17760
    .word 19984,17840
    .word 28176,18000
    .word 3690,18080
    .word 11882,18240
    .word 20074,18320
    .word 28266,18400
    .word 3780,18560
    .word 11972,18640
    .word 20164,18720
    .word 28356,18880
    .word 3870,18960
    .word 12062,19120
    .word 20254,19200
    .word 28446,19280
    .word 3960,19440
    .word 12152,19520
    .word 20344,19680
    .word 28536,19760
    .word 4050,19840
    .word 12242,20000
    .word 20434,20080
    .word 28626,20160
    .word 4140,20320
    .word 12332,20400
    .word 20524,20560
    .word 28716,20640
    .word 4230,20720
    .word 12422,20880
    .word 20614,20960
    .word 28806,21040
    .word 4320,21200
    .word 12512,21280
    .word 20704,21440
    .word 28896,21520
    .word 4410,21600
    .word 12602,21760
    .word 20794,21840
    .word 28986,21920
    .word 4500,22080
    .word 12692,22160
    .word 20884,22320
    .word 29076,22400
    .word 4590,22480
    .word 12782,22640
    .word 20974,22720
    .word 29166,22880
    .word 4680,22960
    .word 12872,23040
    .word 21064,23200
    .word 29256,23280
    .word 4770,23360
    .word 12962,23520
    .word 21154,23600
    .word 29346,23760
    .word 4860,23840
    .word 13052,23920
    .word 21244,24080
    .word 29436,24160
    .word 4950,24240
    .word 13142,24400
    .word 21334,24480
    .word 29526,24640
    .word 5040,24720
    .word 13232,24800
    .word 21424,24960
    .word 29616,25040
    .word 5130,25120
    .word 13322,25280
    .word 21514,25360
    .word 29706,25520
    .word 5220,25600
    .word 13412,25680
    .word 21604,25840
    .word 29796,25920
    .word 5310,26080
    .word 13502,26160
    .word 21694,26240
    .word 29886,26400
    .word 5400,26480
    .word 13592,26560
    .word 21784,26720
    .word 29976,26800
    .word 5490,26960
    .word 13682,27040
    .word 21874,27120
    .word 30066,27280
    .word 5580,27360
    .word 13772,27440
    .word 21964,27600
    .word 30156,27680
    .word 5670,27840
    .word 13862,27920
    .word 22054,28000
    .word 30246,28160
    .word 5760,28240
    .word 13952,28320
    .word 22144,28480
    .word 30336,28560
    .word 5850,28720
    .word 14042,28800
    .word 22234,28880
    .word 30426,29040
    .word 5940,29120
    .word 14132,29280
    .word 22324,29360
    .word 30516,29440
    .word 6030,29600
    .word 14222,29680
    .word 22414,29760
    .word 30606,29920
    .word 6120,30000
    .word 14312,30160
    .word 22504,30240
    .word 30696,30320
    .word 6210,30480
    .word 14402,30560
    .word 22594,30640
    .word 30786,30800
    .word 6300,30880
    .word 14492,31040
    .word 22684,31120
    .word 30876,31200
    .word 6390,31360
    .word 14582,31440
    .word 22774,31520
    .word 30966,31680
    .word 6480,31760
    .word 14672,31920
    .word 22864,32000
    .word 31056,32080
    .word 6570,32240
    .word 14762,32320
    .word 22954,32480
    .word 31146,32560
    .word 6660,32640
    .word 14852,32800
    .word 23044,32880
    .word 31236,32960
    .word 6750,33120
    .word 14942,33200
    .word 23134,33360
    .word 31326,33440
    .word 6840,33520
    .word 15032,33680
    .word 23224,33760
    .word 31416,33840
    .word 6930,34000
    .word 15122,34080
    .word 23314,34240
    .word 31506,34320
    .word 7020,34400
    .word 15212,34560
    .word 23404,34640
    .word 31596,34720
    .word 7110,34880
    .word 15302,34960
    .word 23494,35120
    .word 31686,35200
    .word 7200,35280
    .word 15392,35440
    .word 23584,35520
    .word 31776,35680
    .word 7290,35760
    .word 15482,35840
    .word 23674,36000
    .word 31866,36080
    .word 7380,36160
    .word 15572,36320
    .word 23764,36400
    .word 31956,36560
    .word 7470,36640
    .word 15662,36720
    .word 23854,36880
    .word 32046,36960
    .word 7560,37040
    .word 15752,37200
    .word 23944,37280
    .word 32136,37440
    .word 7650,37520
    .word 15842,37600
    .word 24034,37760
    .word 32226,37840
    .word 7740,37920
    .word 15932,38080
    .word 24124,38160
    .word 32316,38320

# 마지막 행의 반복 종료 기준은 480×80=38400이다.
rows_end: .word 0,38400

# 이전 벡터를 조회하고 BIOS 장비 정보를 흑백으로 설정한다. INT 10h와 1Ch 설치 후 부모로 복귀한다.
install:
    push cs
    pop ds
    mov ax,0x3510
    int 0x21
    mov word ptr [old10-start+0x100],bx
    mov word ptr [old10-start+0x102],es
    mov ax,0x351c
    int 0x21
    mov word ptr [old1c-start+0x100],bx
    mov word ptr [old1c-start+0x102],es
    mov ax,0x0040
    mov es,ax
    mov al,byte ptr es:[0x10]
    mov byte ptr [equip-start+0x100],al
    mov ax,0x0007
    int 0x10
    mov ax,0x0040
    mov es,ax
    or byte ptr es:[0x10],0x30
    push cs
    pop ds
    mov dx,video_hook-start+0x100
    mov ax,0x2510
    int 0x21
    mov dx,tick_hook-start+0x100
    mov ax,0x251c
    int 0x21
    mov dx,msg-start+0x100
    mov ah,9
    int 0x21
    mov dx,(resident_end-start+0x100+15)/16
    retf
msg: .ascii "HGC-to-VGA session V11 installed.$"
.align 2

# 32 KiB 비교 버퍼. 비디오 메모리와 별도로 부모의 메모리에 둔다.
snapshot: .space 32768,0
resident_end:
