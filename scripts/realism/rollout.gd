extends RefCounted
## One switch for the room and local presentation. Legacy always wins.
enum Mode { LEGACY, STUDY, REALISM }


static func mode(args := OS.get_cmdline_user_args()) -> Mode:
	if args.has("--legacy-presentation"):
		return Mode.LEGACY
	if args.has("--rifle-study") and not args.has("--realism"):
		return Mode.STUDY
	return Mode.REALISM


static func enabled(args := OS.get_cmdline_user_args()) -> bool:
	return mode(args) == Mode.REALISM
