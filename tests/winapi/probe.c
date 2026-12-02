#define SECURITY_WIN32
#include <windows.h>
#include <bcrypt.h>
#include <schannel.h>
#include <sspi.h>

/* Use Windows APIs directly so the probe has no Visual C++ runtime dependency. */
static void write_bytes(const char *text, DWORD length)
{
    DWORD written;
    WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), text, length, &written, NULL);
}

#define write_text(text) write_bytes((text), (DWORD)(sizeof(text) - 1))

static void write_status(ULONG status)
{
    static const char hex[] = "0123456789abcdef";
    char text[] = "\"0x00000000\"";
    for (unsigned int i = 0; i < 8; ++i)
        text[10 - i] = hex[(status >> (i * 4)) & 15];
    write_text(text);
}

static void probe_sha256(void)
{
    static const UCHAR expected[] = {
        0xba, 0x78, 0x16, 0xbf, 0x8f, 0x01, 0xcf, 0xea,
        0x41, 0x41, 0x40, 0xde, 0x5d, 0xae, 0x22, 0x23,
        0xb0, 0x03, 0x61, 0xa3, 0x96, 0x17, 0x7a, 0x9c,
        0xb4, 0x10, 0xff, 0x61, 0xf2, 0x00, 0x15, 0xad
    };
    UCHAR message[] = { 'a', 'b', 'c' }, digest[sizeof(expected)];
    BCRYPT_ALG_HANDLE algorithm;
    NTSTATUS status = BCryptOpenAlgorithmProvider(&algorithm, BCRYPT_SHA256_ALGORITHM, NULL, 0);
    BOOL matches = FALSE;

    if (status == 0) {
        status = BCryptHash(algorithm, NULL, 0, message, (ULONG)sizeof(message), digest, (ULONG)sizeof(digest));
        BCryptCloseAlgorithmProvider(algorithm, 0);
        if (status == 0) {
            matches = TRUE;
            for (unsigned int i = 0; i < sizeof(digest); ++i) {
                if (digest[i] != expected[i]) { matches = FALSE; break; }
            }
        }
    }

    write_text("{\"bcrypt_status\":");
    write_status((ULONG)status);
    if (matches) write_text(",\"sha256_matches\":true");
    else write_text(",\"sha256_matches\":false");
}

static void probe_schannel(void)
{
    SCHANNEL_CRED settings;
    CredHandle credential;
    CtxtHandle context;
    TimeStamp expiration;
    ULONG attributes;
    SecBuffer token = { 0, SECBUFFER_TOKEN, NULL };
    SecBufferDesc output = { SECBUFFER_VERSION, 1, &token };
    SECURITY_STATUS status;
    BOOL hello = FALSE;

    SecureZeroMemory(&settings, sizeof(settings));
    settings.dwVersion = SCHANNEL_CRED_VERSION;
    settings.grbitEnabledProtocols = SP_PROT_TLS1_2_CLIENT;
    settings.dwFlags = SCH_CRED_NO_DEFAULT_CREDS;

    status = AcquireCredentialsHandleW(NULL, UNISP_NAME_W, SECPKG_CRED_OUTBOUND,
                                       NULL, &settings, NULL, NULL, &credential, &expiration);
    write_text(",\"schannel_acquire_status\":");
    write_status((ULONG)status);
    write_text(",\"schannel_start_status\":");
    if (status == SEC_E_OK) {
        SecInvalidateHandle(&context);
        /* Create only the first TLS token in memory. No connection is made. */
        status = InitializeSecurityContextW(&credential, NULL, L"localhost",
                                            ISC_REQ_ALLOCATE_MEMORY | ISC_REQ_STREAM,
                                            0, 0, NULL, 0, &context, &output, &attributes, &expiration);
        write_status((ULONG)status);
        if (status == SEC_I_CONTINUE_NEEDED && token.pvBuffer && token.cbBuffer >= 6) {
            const UCHAR *data = token.pvBuffer;
            hello = data[0] == 22 && data[5] == 1; /* TLS handshake record, ClientHello. */
        }
        if (token.pvBuffer) FreeContextBuffer(token.pvBuffer);
        if (SecIsValidHandle(&context)) DeleteSecurityContext(&context);
        FreeCredentialsHandle(&credential);
    } else {
        write_text("null");
    }
    if (hello) write_text(",\"tls_client_hello\":true}\n");
    else write_text(",\"tls_client_hello\":false}\n");
}

void api_probe_entry(void)
{
    probe_sha256();
    probe_schannel();
    ExitProcess(0);
}
