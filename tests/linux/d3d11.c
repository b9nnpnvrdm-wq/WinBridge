// Exercise the Windows graphics path without a commercial game or its assets.
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <stdio.h>

#define CHECK(call) do { HRESULT hr = (call); if (FAILED(hr)) { \
    fprintf(stderr, "%s failed: 0x%08lx\n", #call, (unsigned long)hr); return 1; \
} } while (0)

int main(void)
{
    HWND window = CreateWindowA("STATIC", "WinBridge graphics test", WS_OVERLAPPEDWINDOW | WS_VISIBLE,
                                20, 20, 640, 480, NULL, NULL, GetModuleHandle(NULL), NULL);
    if (!window) return 2;
    DXGI_SWAP_CHAIN_DESC swap = {0};
    swap.BufferDesc.Width = 320;
    swap.BufferDesc.Height = 240;
    swap.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    swap.SampleDesc.Count = 1;
    swap.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    swap.BufferCount = 1;
    swap.OutputWindow = window;
    swap.Windowed = TRUE;
    D3D_FEATURE_LEVEL level = D3D_FEATURE_LEVEL_11_0;
    ID3D11Device *device;
    ID3D11DeviceContext *context;
    IDXGISwapChain *chain;
    CHECK(D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, &level, 1,
        D3D11_SDK_VERSION, &swap, &chain, &device, NULL, &context));

    ID3D11Texture2D *buffer, *copy;
    ID3D11RenderTargetView *target;
    CHECK(IDXGISwapChain_GetBuffer(chain, 0, &IID_ID3D11Texture2D, (void **)&buffer));
    CHECK(ID3D11Device_CreateRenderTargetView(device, (ID3D11Resource *)buffer, NULL, &target));
    D3D11_TEXTURE2D_DESC desc;
    ID3D11Texture2D_GetDesc(buffer, &desc);
    desc.Usage = D3D11_USAGE_STAGING;
    desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    desc.BindFlags = 0;
    desc.MiscFlags = 0;
    CHECK(ID3D11Device_CreateTexture2D(device, &desc, NULL, &copy));
    for (int i = 0; i < 2; ++i) {
        const float color[4] = {1-i, i, 0, 1};
        ID3D11DeviceContext_ClearRenderTargetView(context, target, color);
        ID3D11DeviceContext_CopyResource(context, (ID3D11Resource *)copy, (ID3D11Resource *)buffer);
        D3D11_MAPPED_SUBRESOURCE data;
        CHECK(ID3D11DeviceContext_Map(context, (ID3D11Resource *)copy, 0, D3D11_MAP_READ, 0, &data));
        const BYTE *pixel = (const BYTE *)data.pData + data.RowPitch * 120 + 4 * 160;
        int match = pixel[i] == 255 && pixel[1-i] == 0 && pixel[2] == 0 && pixel[3] == 255;
        ID3D11DeviceContext_Unmap(context, (ID3D11Resource *)copy, 0);
        if (!match) { fprintf(stderr, "Unexpected back buffer color in frame %d\n", i); return 3; }
        CHECK(IDXGISwapChain_Present(chain, 0, 0));
    }
    ID3D11Texture2D_Release(copy);
    ID3D11RenderTargetView_Release(target);
    ID3D11Texture2D_Release(buffer);
    IDXGISwapChain_Release(chain);
    ID3D11DeviceContext_Release(context);
    ID3D11Device_Release(device);
    DestroyWindow(window);
    puts("D3D11_OK feature level 11_0, red and green readback and Present");
    return 0;
}
