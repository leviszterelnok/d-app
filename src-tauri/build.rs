fn main() {
    // A Google-kulcsokat fordításkor olvassuk be (option_env!), ezért újrafordítás kell, ha változnak.
    println!("cargo:rerun-if-env-changed=D_GOOGLE_CLIENT_ID");
    println!("cargo:rerun-if-env-changed=D_GOOGLE_CLIENT_SECRET");
    tauri_build::build()
}
