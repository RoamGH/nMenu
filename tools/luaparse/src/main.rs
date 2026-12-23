use mlua::Lua;

fn main() {
    let lua = Lua::new();
    let mut failed = 0;
    for path in std::env::args().skip(1) {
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
