# run.py TOOL [args...]: run a tool from klipper_port/tools under "python -I" with the three
# modules (pyelftools, capstone, unicorn) on the path. Folders: environment variable
# SINDOH_PYLIBS (separated like PATH), default D:\\DP200\\backup\\tools_ext\\pylibs.
import os, runpy, sys
sys.path[:0] = [p for p in os.environ.get('SINDOH_PYLIBS', r'D:\DP200\backup\tools_ext\pylibs').split(os.pathsep) if p]
tool = sys.argv[1]
if os.sep not in tool and '/' not in tool:
    here = os.path.dirname(os.path.abspath(__file__))
    tool = next((p for p in (os.path.join(here, tool), os.path.join(here, '..', tool)) if os.path.exists(p)), tool)
sys.argv = [tool] + sys.argv[2:]
runpy.run_path(tool, run_name='__main__')
