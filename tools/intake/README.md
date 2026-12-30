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
| `fn.py ELF [-q] FUNC\|0xADDR:SIZE...` | Disassembly of named functions with strings, globals, call names and literals resolved (works on the position-independent 6270 programs) |
| `calls.py ELF [-b] FUNC\|0xADDR:SIZE...` | A function as a list of its calls with their arguments followed back; `-b` adds compares and branches. A switch is one line with its cases and their addresses (both table styles); a call through a register is printed as "call by address" with what the register holds |
| `args.py ELF TARGET... [--tst=MASK,...]` | Every call of a function in the whole program with the constants it is called with (every command number, enable mask, fan number); `--tst` lists who tests a constant |
| `callers.py LISTING SYMS TARGET...` | Who calls a function (from an objdump listing) |
| `xrefpc.py ELF SYM\|0xADDR[:LEN]...` | Functions that reference a global, a string or any address range, with the places: by a pc-relative literal, through the GOT (`got`), or by absolute address (`abs`, the 88PA6170 programs). `xref.py` is the older GOT-only count |
| `dbcalls.py ELF FUNC\|0xADDR:SIZE...` | Every database read and write inside the named functions (it prints nothing without a function; start with `engine_loadDBValue` and loop over the rest): table, column, row argument, target variable; a store per row of a table prints as `str[BASE+N*row]` |
| `dbread.py DATABASE [PAIRS]` | Read any model's database as the motion program does (row `NO=4` for `CONF…`, all rows of the per-material tables), read-only, engine and offset tables only. PAIRS defaults to `db_pairs_1x.txt`, the 211 engine pairs of the 1X's program; it also lists the columns a database has that the list does not name. Run on the four databases we hold (1X, 2X, two DP200) |
| `dblookup.py DATABASE COLS DEFAULTS` | Run a lookup against a database, read-only, engine tables only. COLS and DEFAULTS are files of `dbcalls.py` output lines (the reads, and the `db_set_var` default writes) |
| `sqldefaults.py ELF OUT` | The database the motion program would create: runs the SQL text embedded in it in an in-memory SQLite on the PC and saves the engine tables. This is the first writer of the defaults; the engine reset called from `engine_loadDBValue` then sets the model's own row (`dbcalls.py` on that function, by address if it has no name) |
| `fdt.py DTB` | Device tree as text, the whole tree |
| `dtsum.py DTB [nodes\|pins]` | `nodes`: one line per node (reg, status, compatible, pin group). `pins`: every pin group turned into pads and GPIO numbers with the 88PA6270 rule from stock's `pinconf.sh` (check that the model's script has the same rule) |
| `blk.py ELF FUNC...` | The fields a function stores into its FM command block before sending it, each followed back to a constant, an argument or a global; a store on a condition is marked, word 0 is named as the command number, and a field stored with different values in two branches is listed at the end |
| `sends.py ELF FUNC[,ARG...]...` | Run routines of the motion program one after the other in an emulator on the PC and print every command each would send: core, command number, block fields that are not zero. What `blk.py` reads from the code, this shows for one call, after every mask and clamp. Settings from the database are 0 there, so a routine that checks a limit first may send nothing |
| `ioblk.py LISTING` | The same for the IO command block, from an `fn.py` listing |
| `fieldtst.py ELF GLOBAL [FUNC...]` | Every read and write of a field of a global (the status structure), with the mask tested: which routine waits for which status bit |
| `gpiodec.py LOG` | Decode the GPIO register writes in a probe log |
| `strs.py FILE [N]` | Strings of a file (there is no `strings` in this Git Bash). N is the shortest string shown, 4 unless given: use 3 for material names (PLA, ABS, PVA) |
| `paramblk.py ELF DATABASE [--out=FILE]` | The parameter blocks the motion program writes into the shared memory (filament load, unload, cleaning values): place, size, source global, and each field's database column and value. Also the map of the shared memory. `--global=SYMBOL[+SRC]@OFFSET:SIZE` adds a block the driver set-up copies from a global (`machine_Constraints`, the filtering block), `--word=OFFSET=VALUE` a word the program sets itself (the model word). `--out` writes the file the command probe loads with `--mem` (the set-up blocks: `--pre`) |
| `runfn.py ELF ROUTINE --dump=SYMBOL@OFFSET,... --out=FILE` | Run one computing routine of the motion program in an emulator and save the tables it fills (the ramp tables made at start-up); the probe loads the file with `--pre` |
| `sites.py ELF TARGET [-n=LINES] [--only=CALLER,...]` | Every call of a function in the whole program with the outline lines leading up to it (compares, messages, calls) and the database column behind each field: when each fan is switched and to what |
| `gcodes.py ELF [FILE.gcode...] [--max=N]` | The codes the motion program's print file parser knows, found by following its compares for every letter and number, with the function behind each; with print files, their codes and which of them the parser does not know |
| `pages.py GUI_DIR [PAGE...] [--calls] [--deep]` | The page list of a stock screen app made of web pages (1X, 2X, 7X: the `SVN_GUI` folder): for each page the pages its buttons lead to, directly or through a script function, and with `--calls` the functions its buttons call; at the end the pages only the scripts show |
| `elfabs.py` | Not run by hand: shared by the readers. Tells the two code styles apart (position independent on the 88PA6270 models, absolute addresses on the 88PA6170 models) and turns an absolute literal into its string or global |
| `mpemu.py` | Not run by hand: the motion program in an emulator, shared by `runfn.py`, `sends.py` and the command probe |
| `run.py TOOL ...` | Wrapper for the tools one level up |

`sindoh_engine_gpio.py` needs a listing from
`arm-linux-gnueabihf-objdump -d` (WSL Debian).
