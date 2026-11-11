use eframe::egui;

fn main() -> eframe::Result<()> {
    let options = eframe::NativeOptions {
        viewport: egui::ViewportBuilder::default()
            .with_inner_size([720.0, 480.0])
            .with_min_inner_size([420.0, 300.0]),
        ..Default::default()
    };

    eframe::run_native(
        "D — napló",
        options,
        Box::new(|_creation_context| Ok(Box::<DApp>::default())),
    )
}

#[derive(Default)]
struct DApp {
    entry: String,
}

impl eframe::App for DApp {
    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        ui.heading("D — a saját naplód");
        ui.label("Első lépés: egy ablak és egy írható szövegmező.");
        ui.add_space(12.0);
        ui.add_sized(
            ui.available_size(),
            egui::TextEdit::multiline(&mut self.entry)
                .hint_text("Kezdj el írni…")
                .font(egui::TextStyle::Monospace),
        );
    }
}
