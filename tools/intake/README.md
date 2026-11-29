# Readers for taking in a model from its firmware

Used by [docs/model_intake.md](../../docs/model_intake.md). All run on
the PC, on files, with `python -I` (or `py -3 -I`). They hold no
model's answers.

**Modules.** `pyelftools`, `capstone` and `unicorn` must be found
under `-I`, which ignores the user's site folder. Each reader adds
the folders named in the environment variable `SINDOH_PYLIBS`
(separated like `PATH`); without it, `D:\DP200\backup\tools_ext\pylibs`
(local copies of the three modules). The older tools one level up
(`elfdis.py`, `elfcalls.py`, `kodis.py`, `sindoh_engine_gpio.py`,
`gen_thermistors.py`, `x1_ucode_probe.py`, `x1_cmd_probe.py`) are run
through the wrapper: `py -3 -I tools/intake/run.py x1_cmd_probe.py ...`.

| Reader | What it gives |
|---|---|
| `untar.py TAR DIR LIST` | Unpack an archive on Windows: regular files only, and a full list with link targets |
| `syms.py ELF` | The motion program's function and data symbols |
| `cutsym.py ELF SYMBOL OUT` | Cut a data symbol out (the two core programs) |
| `fn.py ELF [-q] FUNC...` | Disassembly of named functions with strings, globals, call names and literals resolved (works on the position-independent 6270 programs) |
| `calls.py ELF [-b] FUNC...` | A function as a list of its calls with their arguments followed back; `-b` adds compares and branches |
| `args.py ELF TARGET... [--tst=MASK,...]` | Every call of a function in the whole program with the constants it is called with (every command number, enable mask, fan number); `--tst` lists who tests a constant |
| `callers.py LISTING SYMS TARGET...` | Who calls a function (from an objdump listing) |
| `xref.py`, `xrefpc.py` | Functions that reference a global |
| `dbcalls.py ELF` | Every database read and write: table, column, row argument, target variable |
| `dblookup.py LIST DATABASE` | Run a lookup list against a database (engine tables only) |
| `fdt.py DTB` | Device tree as text, one line per node |
| `run.py TOOL ...` | Wrapper for the tools one level up |

`sindoh_engine_gpio.py` needs a listing from
`arm-linux-gnueabihf-objdump -d` (WSL Debian).
