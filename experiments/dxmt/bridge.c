/* Compiled at the end of Wine 11 winemac.drv/window.c for the isolated
 * DXMT v0.81 experiment only. See src/winemetal/unix/winemetal_unix.c
 * in that release. Do not expose Wine's private struct macdrv_win_data:
 * the fourth field of that struct is now geometry rather than a view. */

struct dxmt_window
{
    HWND hwnd;
    macdrv_window window;
    macdrv_view content, client;
    struct macdrv_win_data *locked;
};

extern macdrv_view winbridge_content_view(macdrv_window window);

static struct dxmt_window *dxmt_lock_window(HWND hwnd)
{
    /* The v0.81 caller dereferences the result unconditionally, then calls
     * release on the same thread. A missing window yields a nil view. */
    static __thread struct dxmt_window snapshot;
    struct macdrv_win_data *data = get_win_data(hwnd);
    macdrv_window window = data ? data->cocoa_window : NULL;
    macdrv_view content = window ? winbridge_content_view(window) : NULL;

    snapshot = (struct dxmt_window){ hwnd, window, content, content, data };
    return &snapshot;
}

static void dxmt_unlock_window(struct dxmt_window *snapshot)
{
    release_win_data(snapshot->locked);
    snapshot->locked = NULL;
}

static macdrv_metal_view dxmt_create_view(macdrv_view view, macdrv_metal_device device)
{
    if (!view || !device) return NULL;
    return macdrv_view_create_metal_view(view, device);
}

/* v0.81's version-specific function table. Slot zero isn't used by DXMT. */
__attribute__((visibility("default")))
const struct
{
    void (*init_display_devices)(BOOL);
    struct dxmt_window *(*lock_window)(HWND);
    void (*unlock_window)(struct dxmt_window *);
    macdrv_window (*get_window)(HWND, BOOL);
    macdrv_metal_device (*create_device)(void);
    void (*release_device)(macdrv_metal_device);
    macdrv_metal_view (*create_view)(macdrv_view, macdrv_metal_device);
    macdrv_metal_layer (*get_layer)(macdrv_metal_view);
    void (*release_view)(macdrv_metal_view);
} macdrv_functions = {
    NULL, dxmt_lock_window, dxmt_unlock_window, macdrv_get_cocoa_window,
    macdrv_create_metal_device, macdrv_release_metal_device, dxmt_create_view,
    macdrv_view_get_metal_layer, macdrv_view_release_metal_view
};
