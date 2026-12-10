// Defilade 简体中文汉化：Steam 直启加载器（avrt.dll 代理）
//
// 放在游戏目录，名为 avrt.dll。Defilade.exe 启动时会从游戏目录加载它（系统 avrt.dll 的全部导出都转发给
// System32\avrt.dll，行为不变）。它只做一件事：在 Godot 加载 GDExtension 插件（GodotSteam / Sentry）时，
// 往项目设置里加一条 autoload，指向 游戏目录\Defilade-zh-CN\bootstrap.gd，由它加载汉化。
// 同时加载 mod：游戏目录\mods\<文件夹>\main.gd，每个注册一条 autoload；mod.cfg 里 enabled=false 则跳过。
// 不修改任何 Steam 文件；Steam 更新、验证文件都不会影响它。
// 汉化（Defilade-zh-CN\bootstrap.gd，settings.cfg 里 enabled=false 视为关闭）和 mod 都没有时，什么都不做。
#include <windows.h>
#include <stdint.h>
#include <string.h>
#include "gdextension_interface.h"

// ------------------------------------------------------------------ avrt 转发
#define AVRT_EXPORTS(X) \
	X(AvCreateTaskIndex) X(AvQuerySystemResponsiveness) X(AvQueryTaskIndexValue) \
	X(AvRevertMmThreadCharacteristics) X(AvRtCreateThreadOrderingGroup) \
	X(AvRtCreateThreadOrderingGroupExA) X(AvRtCreateThreadOrderingGroupExW) \
	X(AvRtDeleteThreadOrderingGroup) X(AvRtJoinThreadOrderingGroup) X(AvRtLeaveThreadOrderingGroup) \
	X(AvRtWaitOnThreadOrderingGroup) X(AvSetMmMaxThreadCharacteristicsA) \
	X(AvSetMmMaxThreadCharacteristicsW) X(AvSetMmThreadCharacteristicsA) \
	X(AvSetMmThreadCharacteristicsW) X(AvSetMmThreadPriority) X(AvSetMultimediaMode) \
	X(AvTaskIndexYield) X(AvTaskIndexYieldCancel) X(AvThreadOpenTaskIndex)

#define DECL_PTR(n) void *p_##n = 0;
AVRT_EXPORTS(DECL_PTR)

// 每个导出都是一条 jmp [p_xxx]：参数原样交给系统 avrt.dll
#define STUB(n) \
	__asm__(".globl " #n "\n" #n ":\n\tjmp *p_" #n "(%rip)\n");
AVRT_EXPORTS(STUB)

static void load_real_avrt(void) {
	wchar_t sys[MAX_PATH];
	UINT n = GetSystemDirectoryW(sys, MAX_PATH);
	if (n == 0 || n > MAX_PATH - 12)
		return;
	wcscat(sys, L"\\avrt.dll");
	HMODULE h = LoadLibraryW(sys);
	if (!h)
		return;
#define RESOLVE(n) p_##n = (void *)GetProcAddress(h, #n);
	AVRT_EXPORTS(RESOLVE)
}

// ------------------------------------------------------------------ 汉化与 mod 注入
static char g_boot[MAX_PATH * 3]; // "*D:/.../Defilade-zh-CN/bootstrap.gd"（UTF-8），空 = 不加载汉化
static int g_on = 0;
static int g_done = 0;
static GDExtensionInterfaceGetProcAddress g_gpa = 0;

// mods\<文件夹>\main.gd：每个注册成一条 autoload "Mod_<文件夹>"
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
	for (char *line = buf; line && *line;) {
		char *next = strchr(line, '\n');
		while (*line == ' ' || *line == '\t')
			line++;
		if (strncmp(line, "enabled", 7) == 0) {
			char *v = strchr(line, '=');
			if (v) {
				v++;
				while (*v == ' ' || *v == '\t')
					v++;
				if (strncmp(v, "false", 5) == 0)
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
	lstrcpynW(tmp, path, MAX_PATH * 2);
	for (wchar_t *p = tmp; *p; p++)
		if (*p == L'\\')
			*p = L'/';
	out[0] = '*';
	return WideCharToMultiByte(CP_UTF8, 0, tmp, -1, out + 1, size - 1, 0, 0) != 0;
}

static void find_mods(const wchar_t *dir) {
	wchar_t pat[MAX_PATH * 2];
	wcscpy(pat, dir);
	wcscat(pat, L"mods\\*");
	WIN32_FIND_DATAW fd;
	HANDLE h = FindFirstFileW(pat, &fd);
	if (h == INVALID_HANDLE_VALUE)
		return;
	do {
		if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) || fd.cFileName[0] == L'.')
			continue;
		if (g_mods >= MAX_MODS)
			break;
		wchar_t main[MAX_PATH * 2], cfg[MAX_PATH * 2];
		wcscpy(main, dir);
		wcscat(main, L"mods\\");
		wcscat(main, fd.cFileName);
		wcscpy(cfg, main);
		wcscat(main, L"\\main.gd");
		wcscat(cfg, L"\\mod.cfg");
		if (GetFileAttributesW(main) == INVALID_FILE_ATTRIBUTES || cfg_disabled(cfg))
			continue;
		// autoload 名只能用字母数字下划线：其他字符换成 _
		char *k = g_mod_key[g_mods];
		int n = wsprintfA(k, "autoload/Mod%d_", g_mods + 1);
		for (wchar_t *c = fd.cFileName; *c && n < 150; c++)
			k[n++] = ((*c >= L'a' && *c <= L'z') || (*c >= L'A' && *c <= L'Z') || (*c >= L'0' && *c <= L'9')) ? (char)*c : '_';
		k[n] = 0;
		if (!to_res(main, g_mod_val[g_mods], sizeof(g_mod_val[0])))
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
	wchar_t *slash = wcsrchr(path, L'\\');
	if (!slash)
		return;
	slash[1] = 0;
	wchar_t cfg[MAX_PATH * 2], boot[MAX_PATH * 2];
	wcscpy(boot, path);
	wcscat(boot, L"Defilade-zh-CN\\bootstrap.gd");
	wcscpy(cfg, path);
	wcscat(cfg, L"Defilade-zh-CN\\settings.cfg");
	// 汉化：bootstrap.gd 存在且 settings.cfg 里不是 enabled=false
	if (GetFileAttributesW(boot) != INVALID_FILE_ATTRIBUTES && !cfg_disabled(cfg) && to_res(boot, g_boot, sizeof(g_boot)))
		g_on = 1;
	else
		g_boot[0] = 0;
	find_mods(path);
	if (g_mods > 0)
		g_on = 1;
}

// ProjectSettings.set_setting(key, value)（value 为字符串）
static void set_setting(const char *key, const char *value) {
	GDExtensionInterfaceGlobalGetSingleton get_singleton = (void *)g_gpa("global_get_singleton");
	GDExtensionInterfaceStringNameNewWithUtf8Chars sn_new = (void *)g_gpa("string_name_new_with_utf8_chars");
	GDExtensionInterfaceStringNewWithUtf8Chars s_new = (void *)g_gpa("string_new_with_utf8_chars");
	GDExtensionInterfaceGetVariantFromTypeConstructor from_type = (void *)g_gpa("get_variant_from_type_constructor");
	GDExtensionInterfaceVariantCall vcall = (void *)g_gpa("variant_call");
	GDExtensionInterfaceVariantDestroy vdestroy = (void *)g_gpa("variant_destroy");
	if (!get_singleton || !sn_new || !s_new || !from_type || !vcall || !vdestroy)
		return;
	uint8_t cls[16] = { 0 }, method[16] = { 0 }, k[16] = { 0 }, v[16] = { 0 };
	uint8_t self[32] = { 0 }, vk[32] = { 0 }, vv[32] = { 0 }, ret[32] = { 0 };
	sn_new(cls, "ProjectSettings");
	GDExtensionObjectPtr ps = get_singleton(cls);
	if (!ps)
		return;
	from_type(GDEXTENSION_VARIANT_TYPE_OBJECT)(self, &ps);
	s_new(k, key);
	s_new(v, value);
	from_type(GDEXTENSION_VARIANT_TYPE_STRING)(vk, k);
	from_type(GDEXTENSION_VARIANT_TYPE_STRING)(vv, v);
	sn_new(method, "set_setting");
	GDExtensionConstVariantPtr args[2] = { vk, vv };
	GDExtensionCallError err;
	vcall(self, method, args, 2, ret, &err);
	vdestroy(ret);
	vdestroy(vk);
	vdestroy(vv);
	vdestroy(self);
	// 少量 String/StringName 不释放：只在启动时执行一次
}

static void inject(void) {
	if (g_done || !g_on || !g_gpa)
		return;
	g_done = 1;
	if (g_boot[0])
		set_setting("autoload/DefiladeZhCn", g_boot);
	for (int i = 0; i < g_mods; i++)
		set_setting(g_mod_key[i], g_mod_val[i]);
	set_setting("sentry/options/dsn", ""); // 不把改版游戏的报错发送给开发者
}

// 包装插件的入口：先让原插件填好初始化信息，再在它的第一次初始化回调前执行注入
typedef struct {
	GDExtensionInitializationFunction real_entry;
	void (*real_init)(void *, GDExtensionInitializationLevel);
	void *real_userdata;
} Slot;
static Slot g_slots[2];

static void wrap_init(void *userdata, GDExtensionInitializationLevel level) {
	Slot *s = (Slot *)userdata;
	inject();
	if (s->real_init)
		s->real_init(s->real_userdata, level);
}

static GDExtensionBool wrap_entry(Slot *s, GDExtensionInterfaceGetProcAddress gpa, GDExtensionClassLibraryPtr lib,
		GDExtensionInitialization *r) {
	if (!g_gpa)
		g_gpa = gpa;
	GDExtensionBool ok = s->real_entry(gpa, lib, r);
	if (ok && r && r->initialize) {
		s->real_init = r->initialize;
		s->real_userdata = r->userdata;
		r->initialize = wrap_init;
		r->userdata = s;
	}
	return ok;
}
static GDExtensionBool entry0(GDExtensionInterfaceGetProcAddress g, GDExtensionClassLibraryPtr l, GDExtensionInitialization *r) {
	return wrap_entry(&g_slots[0], g, l, r);
}
static GDExtensionBool entry1(GDExtensionInterfaceGetProcAddress g, GDExtensionClassLibraryPtr l, GDExtensionInitialization *r) {
	return wrap_entry(&g_slots[1], g, l, r);
}

// Defilade.exe 导入表里的 GetProcAddress：找到插件入口时换成包装函数
typedef FARPROC(WINAPI *GPA)(HMODULE, LPCSTR);
static GPA g_real_gpa = 0;

static FARPROC WINAPI hook_gpa(HMODULE m, LPCSTR name) {
	FARPROC p = g_real_gpa(m, name);
	if (p && g_on && ((uintptr_t)name >> 16) != 0) {
		int i = -1;
		if (strcmp(name, "godotsteam_init") == 0)
			i = 0;
		else if (strcmp(name, "sentry_gdextension_init") == 0)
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
	IMAGE_DOS_HEADER *dos = (IMAGE_DOS_HEADER *)base;
	IMAGE_NT_HEADERS *nt = (IMAGE_NT_HEADERS *)(base + dos->e_lfanew);
	IMAGE_DATA_DIRECTORY dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
	if (!dir.VirtualAddress)
		return;
	for (IMAGE_IMPORT_DESCRIPTOR *d = (IMAGE_IMPORT_DESCRIPTOR *)(base + dir.VirtualAddress); d->Name; d++) {
		const char *dll = (const char *)(base + d->Name);
		if (lstrcmpiA(dll, "KERNEL32.dll") != 0)
			continue;
		IMAGE_THUNK_DATA *names = (IMAGE_THUNK_DATA *)(base + (d->OriginalFirstThunk ? d->OriginalFirstThunk : d->FirstThunk));
		IMAGE_THUNK_DATA *iat = (IMAGE_THUNK_DATA *)(base + d->FirstThunk);
		for (; names->u1.AddressOfData; names++, iat++) {
			if (IMAGE_SNAP_BY_ORDINAL(names->u1.Ordinal))
				continue;
			IMAGE_IMPORT_BY_NAME *ibn = (IMAGE_IMPORT_BY_NAME *)(base + names->u1.AddressOfData);
			if (strcmp((const char *)ibn->Name, "GetProcAddress") != 0)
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
		load_real_avrt();
		find_bootstrap(self);
		if (g_on)
			hook_iat();
	}
	return TRUE;
}
