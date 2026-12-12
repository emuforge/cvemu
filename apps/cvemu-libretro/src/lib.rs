//! cvemu as a dual-export core library: exports both emuforge's native zero-overhead C ABI
//! (`emuforge_*`) and the libretro ABI (`retro_*`) over `cvemu::CORE`.

fn identify(path: &std::path::Path) -> Result<forge_c::Identity, String> {
    let bytes = forge_c::forge_app::files::read_game(path, cvemu::CORE.emulator.files)?;
    Ok(forge_c::Identity {
        id: forge_c::forge_app::files::game_id(&bytes),
        ..forge_c::Identity::default()
    })
}

const ASSETS: forge_c::Assets = forge_c::Assets {
    system_id: "colecovision",
    system_name: "ColecoVision",
    controller_svg: Some(include_str!("../../../assets/controller/cvemu-controller.svg")),
    controller_layout: Some(include_str!("../../../assets/controller/cvemu-layout.toml")),
    icon_png: Some(include_bytes!("../../../packaging/linux/cvemu.png")),
    license: "MPL-2.0",
    repository: "emuforge/cvemu",
    identify: Some(identify),
};

forge_libretro::export!(cvemu::CORE);
forge_c::export!(cvemu::CORE, ASSETS);
