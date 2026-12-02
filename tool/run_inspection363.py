"""Select the existing CLI interpreter then execute the read-only inspector."""
import json,os,sys
from pathlib import Path
from run_testflight363 import select_runtime,RuntimeGate,need
def main():
    need(len(sys.argv)==1,'inspection_arguments')
    interpreter,metadata=select_runtime()
    print(json.dumps({'runtime_probe':metadata},sort_keys=True),flush=True)
    helper=Path(__file__).with_name('inspect_testflight363.py');need(helper.is_file(),'inspection_helper_missing')
    os.execv(interpreter,[interpreter,'-B',str(helper)])
if __name__=='__main__':
    try:main()
    except Exception as error:
        raise SystemExit('Inspection runtime stopped: '+(str(error) if isinstance(error,RuntimeGate) else type(error).__name__)) from None
