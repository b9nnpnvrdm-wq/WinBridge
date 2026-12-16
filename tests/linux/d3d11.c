// Exercise the Windows graphics path without a commercial game or its assets.
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>

#define CHECK(call) do { HRESULT hr = (call); if (FAILED(hr)) { \
    fprintf(stderr, "%s failed: 0x%08lx\n", #call, (unsigned long)hr); return 1; \
} } while (0)

// Compile Windows shader bytecode and exercise vertex input, rasterization
// and the pixel shader. A working ClearRenderTargetView alone cannot do this.
static int prepare_triangle(ID3D11Device *device, ID3D11DeviceContext *context,
                            ID3D11RenderTargetView *target)
{
    const char vs[] = "float4 main(float4 p:POSITION):SV_POSITION{return p;}";
    const char ps[] = "float4 main():SV_TARGET{return float4(0,0,1,1);}";
    ID3DBlob *vcode, *pcode;
    CHECK(D3DCompile(vs, sizeof(vs)-1, NULL, NULL, NULL, "main", "vs_5_0", 0, 0, &vcode, NULL));
    CHECK(D3DCompile(ps, sizeof(ps)-1, NULL, NULL, NULL, "main", "ps_5_0", 0, 0, &pcode, NULL));
    ID3D11VertexShader *vertex;
    ID3D11PixelShader *pixel;
    CHECK(ID3D11Device_CreateVertexShader(device, ID3D10Blob_GetBufferPointer(vcode),
        ID3D10Blob_GetBufferSize(vcode), NULL, &vertex));
    CHECK(ID3D11Device_CreatePixelShader(device, ID3D10Blob_GetBufferPointer(pcode),
        ID3D10Blob_GetBufferSize(pcode), NULL, &pixel));
    D3D11_INPUT_ELEMENT_DESC input = {
        "POSITION", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0
    };
    ID3D11InputLayout *layout;
    CHECK(ID3D11Device_CreateInputLayout(device, &input, 1, ID3D10Blob_GetBufferPointer(vcode),
        ID3D10Blob_GetBufferSize(vcode), &layout));
    const float vertices[][4] = {{0, .8f, 0, 1}, {.8f, -.8f, 0, 1}, {-.8f, -.8f, 0, 1}};
    D3D11_BUFFER_DESC desc = {sizeof(vertices), D3D11_USAGE_IMMUTABLE, D3D11_BIND_VERTEX_BUFFER, 0, 0, 0};
    D3D11_SUBRESOURCE_DATA data = {vertices, 0, 0};
    ID3D11Buffer *buffer;
    CHECK(ID3D11Device_CreateBuffer(device, &desc, &data, &buffer));
    UINT stride = sizeof(vertices[0]), offset = 0;
    D3D11_VIEWPORT viewport = {0, 0, 320, 240, 0, 1};
    ID3D11DeviceContext_RSSetViewports(context, 1, &viewport);
    ID3D11DeviceContext_IASetInputLayout(context, layout);
    ID3D11DeviceContext_IASetVertexBuffers(context, 0, 1, &buffer, &stride, &offset);
    ID3D11DeviceContext_IASetPrimitiveTopology(context, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_VSSetShader(context, vertex, NULL, 0);
    ID3D11DeviceContext_PSSetShader(context, pixel, NULL, 0);
    ID3D11DeviceContext_OMSetRenderTargets(context, 1, &target, NULL);
    ID3D11Buffer_Release(buffer);
    ID3D11InputLayout_Release(layout);
    ID3D11PixelShader_Release(pixel);
    ID3D11VertexShader_Release(vertex);
    ID3D10Blob_Release(pcode);
    ID3D10Blob_Release(vcode);
    return 0;
}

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
    if (prepare_triangle(device, context, target)) return 4;
    for (int i = 0; i < 2; ++i) {
        const float color[4] = {1-i, i, 0, 1};
        ID3D11DeviceContext_ClearRenderTargetView(context, target, color);
        ID3D11DeviceContext_Draw(context, 3, 0);
        ID3D11DeviceContext_CopyResource(context, (ID3D11Resource *)copy, (ID3D11Resource *)buffer);
        D3D11_MAPPED_SUBRESOURCE data;
        CHECK(ID3D11DeviceContext_Map(context, (ID3D11Resource *)copy, 0, D3D11_MAP_READ, 0, &data));
        const BYTE *pixel = (const BYTE *)data.pData + data.RowPitch * 120 + 4 * 160;
        const BYTE *corner = (const BYTE *)data.pData + data.RowPitch * 8 + 4 * 8;
        int match = corner[i] == 255 && corner[1-i] == 0 && corner[2] == 0 && corner[3] == 255
                 && pixel[0] == 0 && pixel[1] == 0 && pixel[2] == 255 && pixel[3] == 255;
        ID3D11DeviceContext_Unmap(context, (ID3D11Resource *)copy, 0);
        if (!match) { fprintf(stderr, "Unexpected back buffer color in frame %d\n", i); return 3; }
        CHECK(IDXGISwapChain_Present(chain, 0, 0));
    }
    ID3D11DeviceContext_ClearState(context);
    ID3D11Texture2D_Release(copy);
    ID3D11RenderTargetView_Release(target);
    ID3D11Texture2D_Release(buffer);
    IDXGISwapChain_Release(chain);
    ID3D11DeviceContext_Release(context);
    ID3D11Device_Release(device);
    DestroyWindow(window);
    puts("D3D11_OK feature level 11_0, shader model 5 triangle, two frame readbacks and Present");
    return 0;
}
