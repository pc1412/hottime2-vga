# DUPLE_GM.EXE의 MZ 헤더 제외 적재 이미지 0B50h~0B67h. 총 24바이트.
# 타이틀을 그린 다음 화면 설정 호출 직전. BIOS 키 입력이 Enter일 때만 진행한다.
.intel_syntax noprefix
.code16
.text
wait_enter:
    xor ax,ax
    int 0x16
    cmp al,13
    jne wait_enter
# 원래 8개 인자를 순서대로 스택에 복원한다. 짧은 즉시값 PUSH로 공간을 확보했다.
    push 1
    push 3
    push 0
    push 1
    push 1
    push 1
    push 0
    push 7
# 이후 원래 0B68h의 런타임 호출로 이어진다.
