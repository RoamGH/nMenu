use mlua::Lua;

// luaparse FILE...          compiles each file as Lua 5.4 (no run) and prints syntax errors.
// luaparse --run SCRIPT ... runs SCRIPT (tools/sim.lua) with the remaining arguments in `arg`.
fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let lua = Lua::new();
    if args.first().map(String::as_str) == Some("--run") {
        let script = &args[1];
        let t = lua.create_table().unwrap();
        for (i, a) in args[2..].iter().enumerate() {
            t.set(i + 1, a.as_str()).unwrap();
        }
        lua.globals().set("arg", t).unwrap();
        let text = std::fs::read_to_string(script).expect("script");
        match lua.load(&text).set_name(format!("@{script}")).exec() {
            Ok(()) => {}
            Err(e) => {
                println!("{e}");
                std::process::exit(1);
            }
        }
        return;
    }
    let mut failed = 0;
    for path in args {
        let text = match std::fs::read_to_string(&path) {
            Ok(t) => t,
            Err(e) => {
                println!("{path}: {e}");
                failed += 1;
                continue;
            }
        };
        if let Err(e) = lua.load(&text).set_name(format!("@{path}")).into_function() {
            println!("{e}");
            failed += 1;
        }
    }
    std::process::exit(if failed == 0 { 0 } else { 1 });
}
