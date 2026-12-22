# Python 3 + GNU binutils (x86). 별도 링커 없이 .text만 추출한다.
from pathlib import Path
import hashlib,os,subprocess
os.chdir(Path(__file__).resolve().parent)
# 보유한 V12 실행기에서 원작 드라이버만 읽어 온다.
import sys
if len(sys.argv)==2:
    data=Path(sys.argv[1]).read_bytes()[3:6749]
    if hashlib.sha256(data).hexdigest()!='5a2cfaa4a6055bff9defdfbe420073e416ece67a6fb8058014b170179b6eef20':
        raise SystemExit('Expected HOTVGA.COM from V12')
    Path('AD.BIN').write_bytes(data)
if not Path('AD.BIN').exists():
    raise SystemExit('Usage: python BUILD.PY /path/to/V12/HOTVGA.COM')
def assemble(name,out):
    subprocess.run(['as','--32','-o',name+'.o',name+'.S'],check=True)
    subprocess.run(['objcopy','-O','binary','-j','.text',name+'.o',name+'.raw'],check=True)
    raw=Path(name+'.raw').read_bytes()
    if raw[:256]!=bytes(256): raise ValueError('Unexpected COM origin')
    Path(out).write_bytes(raw[256:])
assemble('CORE','CORE.BIN')
assemble('HOTVGA','HOTVGA.COM')
digest=hashlib.sha256(Path('HOTVGA.COM').read_bytes()).hexdigest()
print(digest)
if digest!='6487a92e14b7576933fc6a84ba64353dcd036b2c1de91ff54c4db277b79ade9e': raise SystemExit('Different from V12')
print('OK: HOTVGA.COM matches V12')
