
# HOT TIME II VGA 실행기 / GNU as, Intel 문법. 16비트 DOS에서 EAX를 사용하므로 386 이상 필요.
.intel_syntax noprefix
.code16
.text

# COM 파일은 PSP 다음 0100h에서 시작한다. 빌드할 때 앞쪽 채움 256바이트를 제거한다.
.org 0x100
jmp main

# 첫 점프로 드라이버를 건너뛴다. 기존 AD 처리기는 CS:0103h에 배치해야 내부 절대 주소가 맞는다.
.org 0x103
.incbin "AD.BIN"
.org 0x1c00

# 부모 프로세스의 스택을 코어 바로 아래에 두고 메모리 블록을 0C00h 문단(48 KiB)으로 줄인다.
main:
 cld
 mov sp,0x3000
 push cs
 pop ds
 push cs
 pop es
 mov bx,0xc00
 mov ah,0x4a
 int 0x21
 jc bad

# BIOS 영상 모드를 확인한다. 복귀 대상은 03h 텍스트 모드이며 BH에 현재 페이지가 온다.
 mov ah,0x0f
 int 0x10
 and al,0x7f
 cmp al,3
 jne bad
 mov [pg-main+0x1c00],bh
 mov ax,cs

# EXEC 인자 중 명령행 꼬리와 기본 FCB 두 개의 세그먼트를 부모 PSP로 맞춘다.
 mov [param-main+0x1c00+4],ax
 mov [param-main+0x1c00+8],ax
 mov [param-main+0x1c00+12],ax

# 코어 기준 세그먼트 = CS + 0300h. 여기서 0100h는 부모의 3100h와 같다.
 add ax,0x300
 mov [core-main+0x1c00+2],ax
 xor ax,ax
 mov es,ax
 cli

# 인터럽트를 잠시 막고 BIOS 장비 워드와 벡터 표를 저장한다. 각 항목은 오프셋과 세그먼트 두 워드다.
 mov ax,es:[0x410]
 mov [equipment-main+0x1c00],ax

# 순서대로 INT 08h(타이머), 09h(키보드), 10h(영상), 1Ch(틱), EFh와 F0h(게임이 사용하는 벡터).
mov eax,es:[32]
mov [vec-main+0x1c00+0],eax
mov eax,es:[36]
mov [vec-main+0x1c00+4],eax
mov eax,es:[64]
mov [vec-main+0x1c00+8],eax
mov eax,es:[112]
mov [vec-main+0x1c00+12],eax
mov eax,es:[956]
mov [vec-main+0x1c00+16],eax
mov eax,es:[960]
mov [vec-main+0x1c00+20],eax
 mov eax,[vec-main+0x1c00+8]

# AD 내부 체인 슬롯에 원래 INT 10h를 기록한 뒤 AD를 먼저 연결한다.
 mov [0x190],eax
 mov word ptr es:[0x40],0x103
 mov es:[0x42],cs
 sti
 mov ds,word ptr [core-main+0x1c00+2]

# 코어 설치 루틴이 AD 앞에 영상 훅을 연결한다. RETF로 돌아오므로 별도 TSR이 남지 않는다.
 lcall [cs:core-main+0x1c00]
 push cs
 pop ds
 push cs
 pop es

# ES:BX는 실행 인자, DS:DX는 파일명. 자식이 끝날 때까지 부모의 코드와 버퍼는 메모리에 유지된다.
 mov bx,(param-main+0x1c00)
 mov dx,(game-main+0x1c00)
 mov ax,0x4b00
 int 0x21
 push cs
 pop ds
 jc cleanup

# AH는 종료 유형, AL은 자식의 반환 코드다. 실행 실패 시 초기값 FFFFh를 유지한다.
 mov ah,0x4d
 int 0x21
 mov [status-main+0x1c00],ax

# 실행 실패와 정상 복귀가 공유하는 정리 경로. 자식 실행 중 별도 TSR이 같은 벡터를 바꾸지 않는다는 전제다.
cleanup:
 cld
 xor ax,ax
 mov es,ax
 cli
mov eax,[vec-main+0x1c00+0]
mov es:[32],eax
mov eax,[vec-main+0x1c00+4]
mov es:[36],eax
mov eax,[vec-main+0x1c00+8]
mov es:[64],eax
mov eax,[vec-main+0x1c00+12]
mov es:[112],eax
mov eax,[vec-main+0x1c00+16]
mov es:[956],eax
mov eax,[vec-main+0x1c00+20]
mov es:[960],eax
 mov ax,[equipment-main+0x1c00]
 mov es:[0x410],ax
 sti

# 장비 워드 복구 후 BIOS로 80열 텍스트 모드와 페이지를 복원한다.
 mov ax,3
 int 0x10
 mov ah,5
 mov al,[pg-main+0x1c00]
 int 0x10
 xor ax,ax
 mov es,ax
mov eax,[vec-main+0x1c00+0]

# 저장한 여섯 벡터를 다시 대조한다. PIT 분주값이나 모든 VGA 레지스터를 검사하는 코드는 아니다.
cmp eax,es:[32]
jne bad
mov eax,[vec-main+0x1c00+4]
cmp eax,es:[36]
jne bad
mov eax,[vec-main+0x1c00+8]
cmp eax,es:[64]
jne bad
mov eax,[vec-main+0x1c00+12]
cmp eax,es:[112]
jne bad
mov eax,[vec-main+0x1c00+16]
cmp eax,es:[956]
jne bad
mov eax,[vec-main+0x1c00+20]
cmp eax,es:[960]
jne bad
 cmp word ptr [status-main+0x1c00],0
 jne bad
 mov dx,(good-main+0x1c00)
 mov ah,9
 int 0x21
 mov ax,0x4c00
 int 0x21

# 초기 조건 불일치 또는 종료 검사 실패. DOS ERRORLEVEL 1로 반환한다.
bad:
 push cs
 pop ds
 mov dx,(error-main+0x1c00)
 mov ah,9
 int 0x21
 mov ax,0x4c01
 int 0x21

# 이하 실행 상태 및 EXEC 매개변수. HT11 문구는 V12 배포본과의 바이너리 일치를 위해 유지한다.
vec: .space 24
equipment: .word 0
status: .word -1
pg: .byte 0
core: .word 0x100,0
param: .word 0,0x80,0,0x5c,0,0x6c,0
game: .asciz "DUPLE_GM.EXE"
good: .ascii "HT11: vectors 08 09 10 1C EF F0 restored.$"
error: .ascii "HT11: check mode 03, game exit or vector status.$"

# 별도로 조립한 VGA 코어를 고정 위치에 삽입한다.
.org 0x3100
.incbin "CORE.BIN"
