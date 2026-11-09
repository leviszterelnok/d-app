// Ne nyisson konzolablakot Windows release buildben.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

fn main() {
    d_app_lib::run()
}
