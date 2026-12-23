local library = os.getenv("SWICUI_DIR") or "../SwicUI"
dofile(library.."/tests/coverage.lua")("LeashViolation", {"tests/run.lua", "tests/time.lua", "tests/settings.lua", "tests/trace.lua", "tests/decision.lua", "tests/opening.lua", "tests/aggro.lua", "tests/player.lua", "tests/group.lua", "tests/summons.lua", "tests/packs.lua", "tests/countdown.lua", "tests/languages.lua"})
