// Defilade 简体中文汉化：Steam 直启加载器（avrt.dll 代理，零 CRT / 零 Loader-Lock 死锁版）
//
// 放在游戏目录，名为 avrt.dll。Defilade.exe 启动时会从游戏目录加载它（系统 avrt.dll 的全部导出采用延迟加载转发给
// System32\avrt.dll，严禁在 DllMain 中调用 LoadLibraryW，避免与 Steam Overlay / 杀软 / 音频钩子产生 Loader-Lock 死锁）。
// 仅依赖 KERNEL32.dll（无 USER32 / 无 UCRT 依赖），兼容所有 Windows 10/11 及精简版系统。
// 同时加载 mod：游戏目录\mods\<文件夹>\main.gd，每个注册一条 autoload；mod.cfg 里 enabled=false 则跳过。
// 不修改任何 Steam 文件；Steam 更新、验证文件都不会影响它。
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>

// ------------------------------------------------------------------ 精简 Godot 4 GDExtension ABI 声明
typedef uint8_t GDExtensionBool;
typedef int32_t GDExtensionInitializationLevel;
typedef void *GDExtensionObjectPtr;
typedef void *GDExtensionVariantPtr;
typedef const void *GDExtensionConstVariantPtr;
typedef void *GDExtensionUninitializedVariantPtr;
typedef const void *GDExtensionConstStringNamePtr;
typedef void *GDExtensionUninitializedStringNamePtr;
typedef void *GDExtensionUninitializedStringPtr;
typedef void *GDExtensionTypePtr;
typedef void *GDExtensionClassLibraryPtr;
typedef void (*GDExtensionInterfaceFunctionPtr)(void);
typedef GDExtensionInterfaceFunctionPtr (*GDExtensionInterfaceGetProcAddress)(const char *p_function_name);

typedef struct {
	int32_t minimum_initialization_level;
	void *userdata;
	void (*initialize)(void *userdata, GDExtensionInitializationLevel p_level);
	void (*deinitialize)(void *userdata, GDExtensionInitializationLevel p_level);
} GDExtensionInitialization;

typedef GDExtensionBool (*GDExtensionInitializationFunction)(
	GDExtensionInterfaceGetProcAddress p_get_proc_address,
	GDExtensionClassLibraryPtr p_library,
	GDExtensionInitialization *r_initialization);

typedef struct {
	int32_t error;
	int32_t argument;
	int32_t expected;
} GDExtensionCallError;

enum {
	GDEXTENSION_VARIANT_TYPE_STRING = 4,
	GDEXTENSION_VARIANT_TYPE_OBJECT = 24,
};

typedef void (*GDExtensionVariantFromTypeConstructorFunc)(GDExtensionUninitializedVariantPtr, GDExtensionTypePtr);
typedef GDExtensionObjectPtr (*GDExtensionInterfaceGlobalGetSingleton)(GDExtensionConstStringNamePtr p_name);
typedef void (*GDExtensionInterfaceStringNameNewWithUtf8Chars)(GDExtensionUninitializedStringNamePtr r_dest, const char *p_contents);
typedef void (*GDExtensionInterfaceStringNewWithUtf8Chars)(GDExtensionUninitializedStringPtr r_dest, const char *p_contents);
typedef GDExtensionVariantFromTypeConstructorFunc (*GDExtensionInterfaceGetVariantFromTypeConstructor)(int32_t p_type);
typedef void (*GDExtensionInterfaceVariantCall)(
	GDExtensionVariantPtr p_self,
	GDExtensionConstStringNamePtr p_method,
	const GDExtensionConstVariantPtr *p_args,
	int64_t p_argument_count,
	GDExtensionUninitializedVariantPtr r_return,
	GDExtensionCallError *r_error);
typedef void (*GDExtensionInterfaceVariantDestroy)(GDExtensionVariantPtr p_self);

// ------------------------------------------------------------------ 零 CRT 轻量字符串工具
static int str_eq(const char *a, const char *b) {
	while (*a && *a == *b) { a++; b++; }
	return *a == *b;
}

static int str_ieq(const char *a, const char *b) {
	while (*a && *b) {
		char ca = (*a >= 'A' && *a <= 'Z') ? (char)(*a + 32) : *a;
		char cb = (*b >= 'A' && *b <= 'Z') ? (char)(*b + 32) : *b;
		if (ca != cb) return 0;
		a++; b++;
	}
	return *a == *b;
}

static int str_starts(const char *s, const char *prefix) {
	while (*prefix) {
		if (*s++ != *prefix++) return 0;
	}
	return 1;
}

static const char *str_chr(const char *s, char c) {
	while (*s) {
		if (*s == c) return s;
		s++;
	}
	return 0;
}

static void w_copy(wchar_t *dst, const wchar_t *src, int cap) {
	int i = 0;
	while (i < cap - 1 && src[i]) { dst[i] = src[i]; i++; }
	dst[i] = 0;
}

static void w_cat(wchar_t *dst, const wchar_t *src, int cap) {
	int i = 0;
	while (i < cap - 1 && dst[i]) i++;
	int j = 0;
	while (i < cap - 1 && src[j]) dst[i++] = src[j++];
	dst[i] = 0;
}

static wchar_t *w_rchr(wchar_t *s, wchar_t c) {
	wchar_t *last = 0;
	while (*s) {
		if (*s == c) last = s;
		s++;
	}
	return last;
}

static void mem_zero(void *p, size_t n) {
	uint8_t *b = (uint8_t *)p;
	while (n--) *b++ = 0;
}

static int fmt_mod_prefix(char *out, int idx) {
	const char *p = "autoload/Mod";
	int n = 0;
	while (*p) out[n++] = *p++;
	if (idx >= 10) out[n++] = (char)('0' + (idx / 10));
	out[n++] = (char)('0' + (idx % 10));
	out[n++] = '_';
	out[n] = 0;
	return n;
}

// ------------------------------------------------------------------ avrt 延迟转发（严禁在 DllMain 中 LoadLibrary）
#define AVRT_EXPORTS(X) \
	X(AvCreateTaskIndex) X(AvQuerySystemResponsiveness) X(AvQueryTaskIndexValue) \
	X(AvRevertMmThreadCharacteristics) X(AvRtCreateThreadOrderingGroup) \
	X(AvRtCreateThreadOrderingGroupExA) X(AvRtCreateThreadOrderingGroupExW) \
	X(AvRtDeleteThreadOrderingGroup) X(AvRtJoinThreadOrderingGroup) X(AvRtLeaveThreadOrderingGroup) \
	X(AvRtWaitOnThreadOrderingGroup) X(AvSetMmMaxThreadCharacteristicsA) \
	X(AvSetMmMaxThreadCharacteristicsW) X(AvSetMmThreadCharacteristicsA) \
	X(AvSetMmThreadCharacteristicsW) X(AvSetMmThreadPriority) X(AvSetMultimediaMode) \
	X(AvTaskIndexYield) X(AvTaskIndexYieldCancel) X(AvThreadOpenTaskIndex)

#define DECL_PTR(n) void * volatile p_##n = 0;
AVRT_EXPORTS(DECL_PTR)

static INIT_ONCE g_avrt_once = INIT_ONCE_STATIC_INIT;

static BOOL CALLBACK init_real_avrt_cb(PINIT_ONCE once, PVOID param, PVOID *ctx) {
	(void)once; (void)param; (void)ctx;
	wchar_t sys[MAX_PATH];
	UINT n = GetSystemDirectoryW(sys, MAX_PATH);
	if (n == 0 || n > MAX_PATH - 12)
		return TRUE;
	w_cat(sys, L"\\avrt.dll", MAX_PATH);
	HMODULE h = LoadLibraryW(sys);
	if (!h)
		return TRUE;
#define RESOLVE(fn) p_##fn = (void *)GetProcAddress(h, #fn);
	AVRT_EXPORTS(RESOLVE)
	return TRUE;
}

void ensure_real_avrt(void) {
	InitOnceExecuteOnce(&g_avrt_once, init_real_avrt_cb, 0, 0);
}

// x64 尾调用桩：首次调用时延迟加载 System32\avrt.dll 并保留 rcx/rdx/r8/r9 与 16 字节栈对齐；
// 若目标导出不存在则安全返回 0，绝不跳空崩溃。
#define STUB(n) \
	__asm__( \
		".globl " #n "\n" \
		#n ":\n" \
		"\tmovq p_" #n "(%rip), %rax\n" \
		"\ttestq %rax, %rax\n" \
		"\tjnz 1f\n" \
		"\tpushq %rcx\n" \
		"\tpushq %rdx\n" \
		"\tpushq %r8\n" \
		"\tpushq %r9\n" \
		"\tsubq $40, %rsp\n" \
		"\tcall ensure_real_avrt\n" \
		"\taddq $40, %rsp\n" \
		"\tpopq %r9\n" \
		"\tpopq %r8\n" \
		"\tpopq %rdx\n" \
		"\tpopq %rcx\n" \
		"\tmovq p_" #n "(%rip), %rax\n" \
		"\ttestq %rax, %rax\n" \
		"\tjz 2f\n" \
		"1:\n" \
		"\tjmp *%rax\n" \
		"2:\n" \
		"\txorl %eax, %eax\n" \
		"\tret\n" \
	);
AVRT_EXPORTS(STUB)

// ------------------------------------------------------------------ 汉化与 mod 注入
static char g_boot[MAX_PATH * 3]; // "*D:/.../Defilade-zh-CN/bootstrap.gd"（UTF-8），空 = 不加载汉化
static int g_on = 0;
static volatile LONG g_done = 0;
static GDExtensionInterfaceGetProcAddress g_gpa = 0;

// mods\<文件夹>\main.gd：每个注册成一条 autoload "Mod<N>_<文件夹>"
#define MAX_MODS 32
static char g_mod_key[MAX_MODS][160];
static char g_mod_val[MAX_MODS][MAX_PATH * 3];
static int g_mods = 0;

// 配置文件里 enabled=false 时返回 1
static int cfg_disabled(const wchar_t *cfg) {
	HANDLE f = CreateFileW(cfg, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, 0, OPEN_EXISTING, 0, 0);
	if (f == INVALID_HANDLE_VALUE)
		return 0;
	char buf[4096];
	DWORD got = 0;
	ReadFile(f, buf, sizeof(buf) - 1, &got, 0);
	CloseHandle(f);
	buf[got] = 0;
	const char *line = buf;
	while (line && *line) {
		const char *next = str_chr(line, '\n');
		while (*line == ' ' || *line == '\t')
			line++;
		if (str_starts(line, "enabled")) {
			const char *v = str_chr(line, '=');
			if (v && (!next || v < next)) {
				v++;
				while (*v == ' ' || *v == '\t')
					v++;
				if (str_starts(v, "false"))
					return 1;
			}
		}
		line = next ? next + 1 : 0;
	}
	return 0;
}

// "*" + 路径（反斜杠换成斜杠）转 UTF-8
static int to_res(const wchar_t *path, char *out, int size) {
	wchar_t tmp[MAX_PATH * 2];
	w_copy(tmp, path, MAX_PATH * 2);
	for (wchar_t *p = tmp; *p; p++)
		if (*p == L'\\')
			*p = L'/';
	out[0] = '*';
	return WideCharToMultiByte(CP_UTF8, 0, tmp, -1, out + 1, size - 1, 0, 0) != 0;
}

static void find_mods(const wchar_t *dir) {
	wchar_t pat[MAX_PATH * 2];
	w_copy(pat, dir, MAX_PATH * 2);
	w_cat(pat, L"mods\\*", MAX_PATH * 2);
	WIN32_FIND_DATAW fd;
	HANDLE h = FindFirstFileW(pat, &fd);
	if (h == INVALID_HANDLE_VALUE)
		return;
	do {
		if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) || fd.cFileName[0] == L'.')
			continue;
		if (g_mods >= MAX_MODS)
			break;
		wchar_t main_gd[MAX_PATH * 2], cfg[MAX_PATH * 2];
		w_copy(main_gd, dir, MAX_PATH * 2);
		w_cat(main_gd, L"mods\\", MAX_PATH * 2);
		w_cat(main_gd, fd.cFileName, MAX_PATH * 2);
		w_copy(cfg, main_gd, MAX_PATH * 2);
		w_cat(main_gd, L"\\main.gd", MAX_PATH * 2);
		w_cat(cfg, L"\\mod.cfg", MAX_PATH * 2);
		if (GetFileAttributesW(main_gd) == INVALID_FILE_ATTRIBUTES || cfg_disabled(cfg))
			continue;
		char *k = g_mod_key[g_mods];
		int n = fmt_mod_prefix(k, g_mods + 1);
		for (wchar_t *c = fd.cFileName; *c && n < 150; c++)
			k[n++] = ((*c >= L'a' && *c <= L'z') || (*c >= L'A' && *c <= L'Z') || (*c >= L'0' && *c <= L'9')) ? (char)*c : '_';
		k[n] = 0;
		if (!to_res(main_gd, g_mod_val[g_mods], (int)sizeof(g_mod_val[0])))
			continue;
		g_mods++;
	} while (FindNextFileW(h, &fd));
	FindClose(h);
}

static void find_bootstrap(HMODULE self) {
	wchar_t path[MAX_PATH * 2];
	DWORD n = GetModuleFileNameW(self, path, MAX_PATH * 2);
	if (n == 0 || n >= MAX_PATH * 2)
		return;
	wchar_t *slash = w_rchr(path, L'\\');
	if (!slash)
		return;
	slash[1] = 0;
	wchar_t cfg[MAX_PATH * 2], boot[MAX_PATH * 2];
	w_copy(boot, path, MAX_PATH * 2);
	w_cat(boot, L"Defilade-zh-CN\\bootstrap.gd", MAX_PATH * 2);
	w_copy(cfg, path, MAX_PATH * 2);
	w_cat(cfg, L"Defilade-zh-CN\\settings.cfg", MAX_PATH * 2);
	if (GetFileAttributesW(boot) != INVALID_FILE_ATTRIBUTES && !cfg_disabled(cfg) && to_res(boot, g_boot, (int)sizeof(g_boot)))
		g_on = 1;
	else
		g_boot[0] = 0;
	find_mods(path);
	if (g_mods > 0)
		g_on = 1;
}

// ProjectSettings.set_setting(key, value)（value 为字符串）
static void set_setting(const char *key, const char *value) {
	GDExtensionInterfaceGlobalGetSingleton get_singleton = (GDExtensionInterfaceGlobalGetSingleton)g_gpa("global_get_singleton");
	GDExtensionInterfaceStringNameNewWithUtf8Chars sn_new = (GDExtensionInterfaceStringNameNewWithUtf8Chars)g_gpa("string_name_new_with_utf8_chars");
	GDExtensionInterfaceStringNewWithUtf8Chars s_new = (GDExtensionInterfaceStringNewWithUtf8Chars)g_gpa("string_new_with_utf8_chars");
	GDExtensionInterfaceGetVariantFromTypeConstructor from_type = (GDExtensionInterfaceGetVariantFromTypeConstructor)g_gpa("get_variant_from_type_constructor");
	GDExtensionInterfaceVariantCall vcall = (GDExtensionInterfaceVariantCall)g_gpa("variant_call");
	GDExtensionInterfaceVariantDestroy vdestroy = (GDExtensionInterfaceVariantDestroy)g_gpa("variant_destroy");
	if (!get_singleton || !sn_new || !s_new || !from_type || !vcall || !vdestroy)
		return;
	uint8_t cls[16], method[16], k[16], v[16];
	uint8_t self_v[32], vk[32], vv[32], ret[32];
	mem_zero(cls, sizeof(cls)); mem_zero(method, sizeof(method));
	mem_zero(k, sizeof(k)); mem_zero(v, sizeof(v));
	mem_zero(self_v, sizeof(self_v)); mem_zero(vk, sizeof(vk));
	mem_zero(vv, sizeof(vv)); mem_zero(ret, sizeof(ret));
	sn_new(cls, "ProjectSettings");
	GDExtensionObjectPtr ps = get_singleton(cls);
	if (!ps)
		return;
	from_type(GDEXTENSION_VARIANT_TYPE_OBJECT)(self_v, &ps);
	s_new(k, key);
	s_new(v, value);
	from_type(GDEXTENSION_VARIANT_TYPE_STRING)(vk, k);
	from_type(GDEXTENSION_VARIANT_TYPE_STRING)(vv, v);
	sn_new(method, "set_setting");
	GDExtensionConstVariantPtr args[2] = { vk, vv };
	GDExtensionCallError err;
	mem_zero(&err, sizeof(err));
	vcall(self_v, method, args, 2, ret, &err);
	vdestroy(ret);
	vdestroy(vk);
	vdestroy(vv);
	vdestroy(self_v);
}

static void inject(void) {
	if (!g_on || !g_gpa)
		return;
	if (InterlockedCompareExchange(&g_done, 1, 0) != 0)
		return;
	if (g_boot[0])
		set_setting("autoload/DefiladeZhCn", g_boot);
	for (int i = 0; i < g_mods; i++)
		set_setting(g_mod_key[i], g_mod_val[i]);
	set_setting("sentry/options/dsn", ""); // 不把改版游戏的报错发送给开发者
}

// 包装插件入口：在第一次初始化回调前执行注入
typedef struct {
	GDExtensionInitializationFunction real_entry;
	void (*real_init)(void *, GDExtensionInitializationLevel);
} Slot;
static Slot g_slots[2];

// Keep the extension's userdata intact for initialize and deinitialize.
static void init0(void *userdata, GDExtensionInitializationLevel level) {
	inject();
	g_slots[0].real_init(userdata, level);
}
static void init1(void *userdata, GDExtensionInitializationLevel level) {
	inject();
	g_slots[1].real_init(userdata, level);
}

static GDExtensionBool wrap_entry(Slot *s, GDExtensionInterfaceGetProcAddress gpa, GDExtensionClassLibraryPtr lib,
		GDExtensionInitialization *r) {
	if (!g_gpa)
		g_gpa = gpa;
	GDExtensionBool ok = s->real_entry(gpa, lib, r);
	if (ok && r && r->initialize) {
		s->real_init = r->initialize;
		r->initialize = s == &g_slots[0] ? init0 : init1;
	}
	return ok;
}
static GDExtensionBool entry0(GDExtensionInterfaceGetProcAddress g, GDExtensionClassLibraryPtr l, GDExtensionInitialization *r) {
	return wrap_entry(&g_slots[0], g, l, r);
}
static GDExtensionBool entry1(GDExtensionInterfaceGetProcAddress g, GDExtensionClassLibraryPtr l, GDExtensionInitialization *r) {
	return wrap_entry(&g_slots[1], g, l, r);
}

typedef FARPROC(WINAPI *GPA)(HMODULE, LPCSTR);
static GPA g_real_gpa = 0;

static FARPROC WINAPI hook_gpa(HMODULE m, LPCSTR name) {
	FARPROC p = g_real_gpa(m, name);
	if (p && g_on && ((uintptr_t)name >> 16) != 0) {
		int i = -1;
		if (str_eq(name, "godotsteam_init"))
			i = 0;
		else if (str_eq(name, "sentry_gdextension_init"))
			i = 1;
		if (i >= 0 && !g_slots[i].real_entry) {
			g_slots[i].real_entry = (GDExtensionInitializationFunction)p;
			return (FARPROC)(i == 0 ? entry0 : entry1);
		}
	}
	return p;
}

static void hook_iat(void) {
	uint8_t *base = (uint8_t *)GetModuleHandleW(0);
	if (!base)
		return;
	IMAGE_DOS_HEADER *dos = (IMAGE_DOS_HEADER *)base;
	if (dos->e_magic != IMAGE_DOS_SIGNATURE)
		return;
	IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(base + dos->e_lfanew);
	if (nt->Signature != IMAGE_NT_SIGNATURE)
		return;
	IMAGE_DATA_DIRECTORY dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
	if (!dir.VirtualAddress)
		return;
	for (IMAGE_IMPORT_DESCRIPTOR *d = (IMAGE_IMPORT_DESCRIPTOR *)(base + dir.VirtualAddress); d->Name; d++) {
		const char *dll = (const char *)(base + d->Name);
		if (!str_ieq(dll, "KERNEL32.dll"))
			continue;
		IMAGE_THUNK_DATA *names = (IMAGE_THUNK_DATA *)(base + (d->OriginalFirstThunk ? d->OriginalFirstThunk : d->FirstThunk));
		IMAGE_THUNK_DATA *iat = (IMAGE_THUNK_DATA *)(base + d->FirstThunk);
		for (; names->u1.AddressOfData; names++, iat++) {
			if (IMAGE_SNAP_BY_ORDINAL(names->u1.Ordinal))
				continue;
			IMAGE_IMPORT_BY_NAME *ibn = (IMAGE_IMPORT_BY_NAME *)(base + names->u1.AddressOfData);
			if (!str_eq((const char *)ibn->Name, "GetProcAddress"))
				continue;
			DWORD old;
			if (VirtualProtect(&iat->u1.Function, sizeof(void *), PAGE_READWRITE, &old)) {
				g_real_gpa = (GPA)iat->u1.Function;
				iat->u1.Function = (ULONG_PTR)hook_gpa;
				VirtualProtect(&iat->u1.Function, sizeof(void *), old, &old);
			}
			return;
		}
	}
}

BOOL WINAPI DllMain(HINSTANCE self, DWORD reason, LPVOID reserved) {
	(void)reserved;
	if (reason == DLL_PROCESS_ATTACH) {
		DisableThreadLibraryCalls(self);
		// 绝不在 DllMain 中调用 LoadLibraryW！仅扫描文件与挂接主程序 IAT。
		find_bootstrap(self);
		if (g_on)
			hook_iat();
	}
	return TRUE;
}
