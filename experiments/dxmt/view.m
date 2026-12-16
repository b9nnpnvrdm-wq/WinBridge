/* Appended to Wine 11 winemac.drv/cocoa_window.m for top-level windows.
 * Wine's client_surface may not exist when the swap chain is created. */
macdrv_view winbridge_content_view(macdrv_window window)
{
    __block macdrv_view result = NULL;
    OnMainThread(^{
        WineContentView *view = [(WineWindow *)window contentView];
        if ([view isKindOfClass:[WineContentView class]]) result = (macdrv_view)view;
    });
    return result;
}
