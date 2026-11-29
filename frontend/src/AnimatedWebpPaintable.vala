public class AnimatedWebpPaintable : GLib.Object, Gdk.Paintable {
    private IrisWebp.Anim anim;
    private int width;
    private int height;
    private Gdk.Texture? current_texture = null;
    private int next_duration_ms = 100;
    private uint timer_id = 0;

    private AnimatedWebpPaintable (owned IrisWebp.Anim anim) {
        this.anim = (owned) anim;
        this.width = this.anim.get_width ();
        this.height = this.anim.get_height ();
        advance_frame ();
    }

    ~AnimatedWebpPaintable () {
        stop ();
    }

    public static AnimatedWebpPaintable? try_from_file (string path) {
        var anim = IrisWebp.Anim.from_file (path);
        if (anim == null) {
            return null;
        }
        return new AnimatedWebpPaintable ((owned) anim);
    }

    public void start () {
        if (timer_id != 0) {
            return;
        }
        timer_id = GLib.Timeout.add ((uint) next_duration_ms, on_tick);
    }

    public void stop () {
        if (timer_id != 0) {
            GLib.Source.remove (timer_id);
            timer_id = 0;
        }
    }

    private bool on_tick () {
        timer_id = 0;
        if (advance_frame ()) {
            invalidate_contents ();
        }
        timer_id = GLib.Timeout.add ((uint) next_duration_ms, on_tick);
        return GLib.Source.REMOVE;
    }

    private bool advance_frame () {
        int duration = 100;
        var bytes = anim.next_frame (out duration);
        if (bytes == null) {
            return false;
        }
        next_duration_ms = duration;
        size_t stride = (size_t) width * 4;
        current_texture = new Gdk.MemoryTexture (
            width,
            height,
            Gdk.MemoryFormat.R8G8B8A8,
            bytes,
            stride
        );
        return true;
    }

    public void snapshot (Gdk.Snapshot snapshot, double width, double height) {
        if (current_texture != null) {
            current_texture.snapshot (snapshot, width, height);
        }
    }

    public Gdk.PaintableFlags get_flags () {
        return Gdk.PaintableFlags.STATIC_SIZE;
    }

    public int get_intrinsic_width () {
        return width;
    }

    public int get_intrinsic_height () {
        return height;
    }

    public double get_intrinsic_aspect_ratio () {
        return height > 0 ? (double) width / (double) height : 0.0;
    }

    public Gdk.Paintable get_current_image () {
        if (current_texture != null) {
            return current_texture;
        }
        return Gdk.Paintable.empty (width, height);
    }
}
