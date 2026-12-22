# HOT TIME II VGA

1992년 이호섭님(단국 컴퓨터 클럽)의 허큘리스 전용 DOS 게임을 VGA에서 실행하기 위한 호환 실행기입니다.
720×348 흑백 화면을 640×480으로 변환합니다.

## 빌드

Python 3와 x86 GNU binutils의 `as`, `objcopy`를 PATH에 등록합니다.
원작 게임과 드라이버 바이너리는 저장소에 포함하지 않습니다.
직접 보유한 V12 실행기의 절대 경로를 지정하세요.

```bat
python BUILD.PY D:\HT12\HOTVGA.COM
```

기존 소스 패키지의 `AD.BIN`을 같은 폴더에 두었다면 `python BUILD.PY`만 실행해도 됩니다.
소스 폴더의 출력 파일을 덮어쓰므로 원본은 별도로 보관하세요.
수정한 빌드는 V12와 해시가 다르면 비교 실패로 표시됩니다.

## DOS에서 실행

V12 게임 폴더 복사본에 실행기를 넣고 `HOTVGA.COM`을 실행합니다. 타이틀에서 Enter를 누르면 시작합니다.

## 소스 안내

- [HOTVGA.S](HOTVGA.S) — 인터럽트 저장과 복구, 자식 프로세스 실행
- [CORE.S](CORE.S) — VGA 화면 변환, 연결선과 미니게임 표시 동기화
- [ENTER.S](ENTER.S) — V12 게임 본체의 Enter 대기 예제. 실행기 빌드에서는 제외합니다.

배포본 HOTVGA.COM SHA-256
6487a92e14b7576933fc6a84ba64353dcd036b2c1de91ff54c4db277b79ade9e

읽는 순서
1. HOTVGA.S의 main → CORE.S의 install → 부모의 EXEC → cleanup
2. CORE.S의 video_hook → hgc_mode → vga_config
3. tick_hook → scan → redraw → paint → restore_write
4. ENTER.S는 게임 본체에 적용된 V12 변경 부분을 설명하는 별도 예제다.
   실행기 빌드에 포함되지 않으며 다시 패치할 필요도 없다.

AD.BIN은 수정된 원작 DUPLE_AD.EXE에서 앞 35바이트를 제외한 처리기 코드와
데이터다. 원저자의 소스는 없으므로 별도로 준비해야 한다. 해당 파일과 원작
게임의 권리는 원저작자에게 있다. 게임 본체와 데이터 파일은 이 소스 묶음에
없다. 실행 시험은 V12 게임 폴더 복사본에서 진행한다.
386 이상, VGA, DOS 텍스트 모드 03h 기준. B000-B7FF는 UMB 용도로 사용하지
않도록 한다. 실행 중 리셋이나 예외로 중단되면 종료 복구가 보장되지 않는다.
