"""Run addon behavior tests with Lua 5.1 (pip install lupa)."""
from pathlib import Path
import argparse
from lupa.lua51 import LuaRuntime

parser = argparse.ArgumentParser()
parser.add_argument("--blizzard-entry", type=Path, help="Run against Blizzard's actual DamageMeterEntry.lua")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().ADDON_PATH = str(root).replace("\\", "/")
lua.globals().BLIZZARD_ENTRY_PATH = str(args.blizzard_entry).replace("\\", "/") if args.blizzard_entry else None
lua.execute((Path(__file__).with_name("test_addon.lua")).read_text(encoding="utf-8"))
