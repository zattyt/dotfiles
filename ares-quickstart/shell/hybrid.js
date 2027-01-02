import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

// Aggregate guest counters. Linux already includes guest time in user and nice.
export function sample(stat, memory, last) {
    const ticks = stat.split('\n', 1)[0].trim().split(/\s+/).slice(1, 9).map(Number);
    const total = ticks.reduce((a,b) => a + b, 0);
    const idle = ticks[3] + ticks[4];
    const kb = key => Number(memory.match(new RegExp('^' + key + ':\\s+(\\d+)', 'm'))?.[1]);
    const used = (kb('MemTotal') - kb('MemAvailable')) / 1048576;
    if (![total, idle, used].every(Number.isFinite) || used < 0)
        throw new Error('Missing Linux resource counters');
    const busy = last && total > last.total ?
        Math.round(100 * (1 - (idle - last.idle) / (total - last.total))) : null;
    return {total, idle, cpu: busy === null ? '–' : Math.max(0, Math.min(100, busy)) + '%',
        ram: used.toFixed(1) + 'G'};
}

export class Hybrid {
    constructor(owner) {
        this.owner = owner;
        this.clock = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
        this.stats = new St.BoxLayout({style_class:'ares-stats', y_align:Clutter.ActorAlign.CENTER});
        const item = text => {
            const label = new St.Label({text, style_class:text ? 'ares-key' : 'ares-value'});
            this.stats.add_child(label);
            return label;
        };
        item('CPU');
        this.cpu = item('');
        item('RAM');
        this.ram = item('');
        Main.panel._rightBox.insert_child_at_index(this.stats, 0);
        Main.panel.add_style_class_name('ares-hybrid');
        this.activities = Main.panel.statusArea.activities?.container;
        this.wasVisible = this.activities?.visible;
        this.activities?.hide();
        this.resize();
        this.bin = owner.p?.timestamps === false ? null : Main.messageTray?._bannerBin;
        if (this.bin) {
            this.added = this.bin.connect('child-added', (_, actor) => this.stamp(actor));
            this.removed = this.bin.connect('child-removed', (_, actor) => this.unstamp(actor));
            for (const actor of this.bin.get_children()) this.stamp(actor);
        }
    }

    resize() {
        const scale = St.ThemeContext.get_for_stage(global.stage).scale_factor;
        const width = (Main.layoutManager.primaryMonitor?.width ?? 0) / scale;
        this.owner.toggle.visible = width >= 1120;
        this.stats.visible = this.owner.p?.meters !== false && width >= 1060;
        this.owner.strip.visible = width >= 800;
        this.owner.paint();
        if (!this.stats.visible) this.stop();
        else if (!this.timer) {
            this.update();
            this.timer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 3, () => {
                this.update();
                return GLib.SOURCE_CONTINUE;
            });
        }
    }

    update() {
        try {
            const read = file => new TextDecoder().decode(GLib.file_get_contents(file)[1]);
            this.last = sample(read('/proc/stat'), read('/proc/meminfo'), this.last);
            this.cpu.text = this.last.cpu;
            this.ram.text = this.last.ram;
        } catch {
            this.cpu.text = this.ram.text = '–';
            this.last = null;
        }
    }

    // Only touch transient banners. Keep native relative times in the calendar.
    stamp(actor) {
        const label = actor._header?.timeLabel;
        if (!label || !actor.has_style_class_name('notification-banner')) return;
        if (this.current) this.unstamp(this.current.actor);
        const show = () => {
            const when = actor.datetime?.to_local();
            if (when) label.text = when.format(this.clock.get_string('clock-format') === '12h'
                ? '%l:%M %p' : '%H:%M').trim();
        };
        this.current = {actor, label, mapped:label.connect_after('map', show),
            changed:actor.connect_after('notify::datetime', show)};
        show();
    }

    unstamp(actor) {
        if (actor !== this.current?.actor) return;
        const {label, mapped, changed} = this.current;
        this.current = null;
        actor.disconnect(changed);
        label.disconnect(mapped);
        label._updateText?.();
    }

    stop() {
        if (this.timer) GLib.Source.remove(this.timer);
        this.timer = 0;
        this.last = null;
    }

    destroy() {
        this.stop();
        if (this.current) this.unstamp(this.current.actor);
        if (this.bin) {
            this.bin.disconnect(this.added);
            this.bin.disconnect(this.removed);
        }
        this.stats.destroy();
        Main.panel.remove_style_class_name('ares-hybrid');
        if (this.wasVisible) this.activities.show();
    }
}
