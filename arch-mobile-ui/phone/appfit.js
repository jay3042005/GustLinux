.pragma library
// Store overrides as mode:id. Only the first colon separates the two fields.
function choice(id, overrides) {
    for (const row of overrides) {
        const colon = row.indexOf(":");
        if (row.slice(colon + 1) === id) return row.slice(0, colon);
    }
    return "default";
}

function change(id, mode, overrides) {
    const next = overrides.filter(row => row.slice(row.indexOf(":") + 1) !== id);
    if (mode !== "default") next.push(mode + ":" + id);
    return next;
}

function supported(app) {
    return app && !app.runInTerminal && !app.id.startsWith("phone-") && !app.id.startsWith("apklayer-");
}

// Apply scaling only to this process, never to the compositor, shell or external monitor.
// Work on the parsed argv, not a shell string. Flatpak consumes its options before the app ID.
function command(app, settings, width, pixelRatio) {
    const args = app.command;
    if (!supported(app) || !args.length) return args;
    const override = choice(app.id, settings.scaleOverrides);
    const mode = override === "default" ? settings.appScale : override;
    const chromium = /^(chromium|org\.chromium\.Chromium|google-chrome(-stable)?|com\.google\.Chrome|brave-browser|com\.brave\.Browser|code|com\.visualstudio\.code|codium|discord|com\.discordapp\.Discord)$/i.test(app.id);
    const desktop = chromium || /^(org\.kde\.|org\.libreoffice\.|libreoffice-|org\.gimp\.|org\.inkscape\.|org\.videolan\.|vlc$|io\.missioncenter\.)/i.test(app.id);
    const factor = mode === "small" ? 0.70 : mode === "compact" || (mode === "auto" && desktop && width < 500) ? 0.85 : 1;
    if (factor === 1) return args;
    const flatpak = /(^|\/)flatpak$/.test(args[0]) && args[1] === "run";
    if (chromium) {
        if (args.some(a => a.startsWith("--force-device-scale-factor"))) return args;
        // Put the flag before any file-forwarding markers, not inside the forwarded URLs.
        const at = flatpak ? args.findIndex((a, i) => i > 1 && !a.startsWith("-")) : 0;
        if (at < 0) return args;
        return [...args.slice(0, at + 1), "--force-device-scale-factor=" + (pixelRatio * factor).toFixed(2), ...args.slice(at + 1)];
    }
    const vars = ["QT_SCALE_FACTOR=" + factor, "GDK_DPI_SCALE=" + factor];
    return flatpak ? [...args.slice(0, 2), ...vars.map(v => "--env=" + v), ...args.slice(2)] : ["env", ...vars, ...args];
}
