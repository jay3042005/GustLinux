.pragma library
// How the home screen divides itself, for any size of screen. All lengths in points.

// tile: the icon, cell: the least width it needs, gap: from the name to the next icon, least: columns
// a narrow screen has too; the icons get smaller there.
const looks = {
    large: { tile: 66, cell: 86, gap: 18, least: 4 },
    normal: { tile: 58, cell: 78, gap: 16, least: 4 },
    compact: { tile: 50, cell: 64, gap: 14, least: 5 }
};
const top = 44, side = 14, foot = 30;       // status bar, edges, room for the line at the bottom
const between = 6 + 28 + 12;                // the search pill over the dock, and the space around it

// look: large, normal or compact; names: apps have their name below; cards: the widgets are wanted
function fit(width, height, look, names, cards) {
    const l = looks[look] ?? looks.normal;
    const columns = Math.max(l.least, Math.floor((width - 2 * side) / l.cell)), across = Math.floor((width - 2 * side) / columns);
    const tile = Math.min(l.tile, across - 12), dock = tile + 28;
    const page = height - top - between - dock - foot, room = page - 8;
    const least = tile + l.gap + (names ? 20 : 8);
    const rows = Math.max(1, Math.floor(room / least)), free = page - 20;
    // What is left over goes between the rows, but they do not drift apart, and on a short screen the
    // widgets need it more.
    const down = Math.floor(Math.min(least * 1.15, room / rows, cards ? Math.max(least, free - 260) : room));

    // The first page: as many rows as leave the widgets their full size, two when they still fit in a
    // smaller one, and no widgets where they could not be read.
    const full = (width - 54) / 1.08 + 58, shown = cards && free - down >= 245;
    const first = !shown ? rows : Math.max(1, Math.min(rows, Math.max(Math.floor((free - full) / down), Math.min(2, Math.floor((free - 260) / down)))));

    const slots = Math.min(columns, Math.floor((width - 40) / (tile + 9)));
    return {
        tile: tile, columns: columns, rows: rows, across: across, down: down, left: Math.floor((width - columns * across) / 2),
        cards: shown, first: first * columns, each: rows * columns,
        dock: dock, slots: slots, slot: Math.floor(Math.min(tile + 20, (width - 40) / slots))
    };
}

// The first page holds only pinned apps. The ones without room there lead the other pages.
function split(pinned, others, first, each) {
    const rest = [...pinned.slice(first), ...others], out = [pinned.slice(0, first)];
    for (let i = 0; i < rest.length; i += each) out.push(rest.slice(i, i + each));
    return out;
}
