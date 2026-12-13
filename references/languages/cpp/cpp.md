---
title: "C++: value semantics, RAII and zero-cost abstraction"
topic: "languages/cpp/cpp"
scope: "Modern C++ object model, ownership, templates, STL, build systems, ABI, concurrency and cross-platform toolchains"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://eel.is/c++draft/
  - https://en.cppreference.com/w/
  - https://cmake.org/documentation/
  - https://clang.llvm.org/docs/
  - https://learn.microsoft.com/en-us/cpp/
related:
  - references/languages/c/c.md
  - references/languages/rust/rust.md
  - references/engineering/tooling/build-systems.md
  - references/engineering/debugging/debugging.md
---

# C++

C++ combines C's machine-level control with value semantics, deterministic
destruction, generic programming and a large standard library. The language is
at its best when ownership is expressed in types and lifetimes are bounded by
scope; it is at its worst when those rules are bypassed with raw pointers,
manual `new`/`delete`, and APIs that leave ownership ambiguous.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Templates and generic code](#templates-and-generic-code)
- [Concurrency](#concurrency)
- [Platform notes](#platform-notes)
- [ABI and library boundaries](#abi-and-library-boundaries)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a C++ project and choosing a standard, build system and layout.
- Reviewing ownership, lifetime or exception-safety problems.
- Designing a library boundary that must stay ABI-stable.
- Porting between MSVC, GCC and Clang, or between Linux, Windows and macOS.
- Diagnosing template errors, link errors, crashes at destruction, or races.

For plain C ABI and POSIX/Win32 details read `references/languages/c/c.md`. For a
memory-safe alternative with comparable performance read
`references/languages/rust/rust.md`. For CMake beyond the basics read
`references/engineering/tooling/build-systems.md`.

## The model

### Values, references and lifetimes

A C++ object occupies storage from the end of its constructor to the start of
its destructor. Scope determines destruction order: members in reverse
declaration order, locals in reverse construction order. That guarantee is the
foundation of RAII — resources are released by destructors, including during
stack unwinding after an exception.

```cpp
{
    std::ofstream out{"log.txt"};      // opens
    out << "started\n";
}                                       // closes even if an exception is thrown
```

### Rule of zero, three and five

- **Rule of zero:** if a class holds members that manage themselves
  (`std::string`, `std::vector`, `std::unique_ptr`), write no destructor, copy
  or move operations. The compiler-generated ones are correct.
- **Rule of three:** if you write a destructor, copy constructor or copy
  assignment, you probably need all three.
- **Rule of five:** add move constructor and move assignment to the three.

```cpp
class Buffer {
public:
    explicit Buffer(std::size_t n) : data_(new unsigned char[n]), size_(n) {}
    ~Buffer() { delete[] data_; }

    Buffer(const Buffer& other) : data_(new unsigned char[other.size_]), size_(other.size_) {
        std::copy_n(other.data_, size_, data_);
    }
    Buffer& operator=(const Buffer& other) {
        if (this != &other) {
            Buffer tmp{other};          // copy-and-swap: strong exception guarantee
            swap(tmp);
        }
        return *this;
    }
    Buffer(Buffer&& other) noexcept : data_(other.data_), size_(other.size_) {
        other.data_ = nullptr;
        other.size_ = 0;
    }
    Buffer& operator=(Buffer&& other) noexcept {
        if (this != &other) { delete[] data_; data_ = other.data_; size_ = other.size_;
                              other.data_ = nullptr; other.size_ = 0; }
        return *this;
    }
    void swap(Buffer& other) noexcept { std::swap(data_, other.data_); std::swap(size_, other.size_); }

private:
    unsigned char* data_;
    std::size_t size_;
};
```

This is the manual form. In production, `std::vector<unsigned char>` gives the
same behaviour with less code and no `new`. Write the five only when you are
implementing a resource-owning primitive.

### Move semantics

`std::move` is a cast to an rvalue reference; it does not move anything by
itself. A moved-from object is valid but unspecified: you may destroy it or
assign to it, not read its value.

```cpp
std::vector<int> a{1, 2, 3};
std::vector<int> b = std::move(a);   // b owns the storage; a is empty in practice
// do not use a's contents here
```

Returning a local by value is efficient because of copy elision (guaranteed in
C++17 for prvalues) and move construction. Do not `return std::move(local);` —
it inhibits elision.

### Virtual dispatch

Polymorphism through base classes requires a virtual destructor if deletion
happens through a base pointer. Object slicing occurs when a derived object is
copied into a base value.

```cpp
struct Shape {
    virtual ~Shape() = default;
    virtual double area() const = 0;
};

struct Circle final : Shape {
    explicit Circle(double r) : r_(r) {}
    double area() const override { return 3.141592653589793 * r_ * r_; }
private:
    double r_;
};

void print_area(const Shape& s) { std::cout << s.area() << '\n'; }
```

`override` and `final` turn silent signature mistakes into compiler errors. Use
them. Prefer value types and templates when the set of types is known at
compile time; virtual dispatch is for runtime extension points.

## Working knowledge

### Project layout and CMake

```text
app/
├── CMakeLists.txt
├── include/app/core.hpp
├── src/core.cpp
├── src/main.cpp
└── tests/core_test.cpp
```

```cmake
cmake_minimum_required(VERSION 3.24)
project(app LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_library(app_core src/core.cpp)
target_include_directories(app_core PUBLIC include)
target_compile_features(app_core PUBLIC cxx_std_20)
target_compile_options(app_core PRIVATE
  $<$<CXX_COMPILER_ID:GNU,Clang>:-Wall -Wextra -Wpedantic -Wconversion -Wshadow>
  $<$<CXX_COMPILER_ID:MSVC>:/W4 /permissive- /Zc:__cplusplus>)

add_executable(app src/main.cpp)
target_link_libraries(app PRIVATE app_core)

include(CTest)
if(BUILD_TESTING)
  add_executable(core_test tests/core_test.cpp)
  target_link_libraries(core_test PRIVATE app_core)
  add_test(NAME core COMMAND core_test)
endif()
```

Use target-based CMake (`target_link_libraries`, `target_compile_features`) and
avoid global `CMAKE_CXX_FLAGS`. Export a config file (`install(EXPORT ...)`) if
other projects consume the library.

### Build commands

```bash
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build
ctest --test-dir build --output-on-failure

# Direct compiler invocation for a single file
g++ -std=c++20 -O2 -Wall -Wextra -Iinclude src/main.cpp src/core.cpp -o app
clang++ -std=c++20 -O2 -Wall -Wextra -Iinclude src/main.cpp src/core.cpp -o app
cl /std:c++20 /EHsc /W4 /permissive- /Iinclude src\main.cpp src\core.cpp /Fe:app.exe
```

### Standard library that earns its use

| Facility | Use | Watch |
| --- | --- | --- |
| `std::string` / `std::string_view` | Text ownership vs non-owning view | A view dangles if the string dies or reallocates |
| `std::vector` | Default sequence | Iterator invalidation on growth |
| `std::array` | Fixed-size, no heap | Size must be compile-time |
| `std::optional` | Absence of a value | Not for errors that need detail |
| `std::variant` | Type-safe union | `std::visit` boilerplate; valueless state |
| `std::expected` | Value or error (C++23) | Check availability in your standard library |
| `std::unique_ptr` | Sole ownership | Custom deleter for C resources |
| `std::shared_ptr` | Shared ownership | Cycles, atomic refcount cost, unclear lifetime |
| `std::span` | Non-owning contiguous view (C++20) | Same lifetime rules as `string_view` |
| `std::ranges` | Composable algorithms (C++20) | Compile time and error messages |

```cpp
#include <memory>
#include <cstdio>

struct FileCloser { void operator()(std::FILE* f) const noexcept { if (f) std::fclose(f); } };
using FilePtr = std::unique_ptr<std::FILE, FileCloser>;

FilePtr open_file(const char* path) {
    return FilePtr{std::fopen(path, "rb")};
}
```

### Error handling

Choose one strategy per boundary:

- **Exceptions** inside application code where failure is exceptional and
  destructors must run. Documents and tests must account for them.
- **`std::optional`** for expected absence without detail.
- **`std::expected<T, E>`** (C++23, or a backport) for recoverable errors with
  context.
- **Error codes** at C ABI boundaries, because exceptions must not cross them.

Never throw from a destructor. If cleanup can fail, provide an explicit
`close()` and make the destructor a no-fail fallback.

## Templates and generic code

Templates instantiate per type; the definition must be visible where used
(header, or explicit instantiation).

```cpp
template <class T>
concept Numeric = std::integral<T> || std::floating_point<T>;

template <Numeric T>
constexpr T clamp(T value, T lo, T hi) {
    return value < lo ? lo : (hi < value ? hi : value);
}
```

Concepts (C++20) produce readable errors and express requirements directly.
Before concepts, SFINAE and `enable_if` filled that role; recognise them in
older code but do not write new code that way.

Template pitfalls:

- **Code bloat:** every instantiation is compiled. Move non-dependent code into
  a non-template base or a `.cpp` file.
- **Two-phase lookup:** dependent names need `typename` and `template`
  disambiguation.
- **Compile-time cost:** heavy templates dominate build time; measure with
  `-ftime-trace` (Clang) or `/Bt+` (MSVC).
- **ODR violations:** two definitions of the same inline/template entity that
  differ across translation units are undefined behaviour, often silent.

## Concurrency

```cpp
#include <atomic>
#include <thread>
#include <vector>

std::atomic<int> counter{0};

void worker() {
    for (int i = 0; i < 1000; ++i) counter.fetch_add(1, std::memory_order_relaxed);
}

int main() {
    std::vector<std::thread> threads;
    for (int i = 0; i < 4; ++i) threads.emplace_back(worker);
    for (auto& t : threads) t.join();
    return counter.load() == 4000 ? 0 : 1;
}
```

- `std::thread` is joinable or detached; destroying a joinable thread calls
  `std::terminate`. `std::jthread` (C++20) joins and supports stop tokens.
- `std::mutex` with `std::scoped_lock` avoids manual lock/unlock. Lock multiple
  mutexes with `std::scoped_lock(a, b)` to avoid deadlock.
- Atomics require a memory order. `relaxed` is only for counters and statistics;
  publishing data needs `release`/`acquire` or `seq_cst`.
- Condition variables wait on a predicate in a loop; spurious wakeups are real.
- Data races are undefined behaviour, not "a wrong value". ThreadSanitizer is
  the practical detector.

## Platform notes

### Linux

- GCC and Clang are both first-class. `libstdc++` (GCC) and `libc++` (LLVM) are
  different ABIs; do not mix them across a shared-library boundary.
- Symbol visibility: compile with `-fvisibility=hidden` and export explicitly
  with `__attribute__((visibility("default")))` to keep the ABI small.
- Version shared libraries with a soname; check with `readelf -d`.
- C++ standard library debug mode (`-D_GLIBCXX_DEBUG`) catches iterator misuse
  but changes ABI; use it in test builds only.

### Windows

- MSVC is the reference ABI. `/EHsc` enables standard exception handling;
  `/permissive-` enforces conformance; `/Zc:__cplusplus` reports the real
  standard version.
- **Do not pass C++ objects across a DLL boundary** unless both sides use the
  same compiler, standard library and CRT (`/MD` vs `/MT`). Export a C-style
  interface or a pure-virtual interface with a factory and a destroy function.
- `__declspec(dllexport/dllimport)` must be consistent. Use a macro:
  `#ifdef APP_BUILD_DLL #define APP_API __declspec(dllexport) #else ...`.
- Paths are UTF-16. `std::filesystem::path` stores `wchar_t` on Windows;
  converting with `path.string()` can throw for non-ASCII names. Use
  `u8string()` carefully and wide APIs at the edge.
- MinGW-w64 uses the Itanium C++ ABI and cannot link against MSVC-built C++
  libraries. Plain C interfaces are the portable bridge.

### macOS

Apple Clang is the system compiler; `libc++` is the standard library. Build
universal binaries with `-arch arm64 -arch x86_64`. Deployment target and SDK
selection (`-mmacosx-version-min`, `-isysroot`) determine which APIs are
available. Code signing and hardened runtime apply to distributed apps.

## ABI and library boundaries

C++ has no stable cross-compiler ABI. Within one compiler family, ABI breaks
come from:

- adding/removing virtual functions or data members of exported classes;
- changing inline function bodies that callers instantiated;
- changing template definitions used by callers;
- standard library ABI changes (for example libstdc++'s dual `std::string`
  ABI controlled by `_GLIBCXX_USE_CXX11_ABI`);
- exception propagation across a boundary built with different flags.

Design stable boundaries as C functions or abstract interfaces with factories:

```cpp
// Public C++ interface, stable as long as the vtable order is unchanged.
struct Plugin {
    virtual ~Plugin() = default;
    virtual const char* name() const = 0;
    virtual int run(int argc, const char* const* argv) = 0;
};

extern "C" APP_API Plugin* create_plugin();
extern "C" APP_API void destroy_plugin(Plugin*);
```

Even this requires the same runtime for exceptions and allocation. For true
cross-compiler stability, use a C ABI and opaque handles.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | GCC or Clang with CMake/Meson; `.so`/`.a`, `pkg-config`, RPATH or `$ORIGIN` for bundled libraries. |
| Windows | MSVC or clang-cl; `__declspec(dllexport)` or `.def` files, MSVC runtime `/MD` vs `/MT`, PDBs. |
| Cross-compilation | MinGW-w64 or `clang --target=... --sysroot`; a CMake toolchain file; native dependencies must be built for the target. |
| Packaging | CMake `install()` + CPack, vcpkg/Conan for dependencies, AppImage/Flatpak and MSI/WiX for installers. |
| Security | Memory safety is manual: ASan/UBSan, `-fstack-protector`, PIE/RELRO, Control Flow Guard on MSVC. |
| Debugging | GDB/LLDB with DWARF; WinDbg/cdb with PDBs; `nm`/`objdump`/`dumpbin` for symbols. |

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Crash in `delete` through base pointer | Base destructor not virtual | `virtual ~Base() = default;` |
| Derived behaviour disappears | Object slicing (copied into base value) | Hold by reference or pointer; make base abstract |
| Garbage after `std::move` | Reading a moved-from object | Treat moved-from as empty; reassign before use |
| Random crashes at exit | Static initialisation order across translation units | Function-local statics; avoid cross-TU globals |
| `terminate` called during unwinding | Exception escaping a destructor or `noexcept` function | Catch inside destructors; keep `noexcept` honest |
| Link error only on Windows | Calling convention or `dllimport` mismatch | Match declarations; export a C interface |
| Works in Debug, wrong in Release | UB, uninitialised memory, or strict aliasing | UBSan/ASan; initialise members; avoid type punning |
| Memory grows without bound | `shared_ptr` cycle | `weak_ptr` for back-references; break cycles |
| Iterator crash after insertion | Iterator invalidation (`vector`, `unordered_map`) | Reacquire iterators; reserve; use indices |
| Template error wall | Unconstrained template | Add concepts; static_assert key requirements |
| `std::string_view` garbage | Underlying string destroyed or reallocated | Own the string or keep the view scoped |
| ODR/link duplicate symbol | Inline function or template defined differently | Single definition; anonymous namespace for internals |

## Verification

```bash
# Debug build with sanitizers
cmake -S . -B build-asan -G Ninja \
  -DCMAKE_BUILD_TYPE=Debug \
  -DCMAKE_CXX_FLAGS="-fsanitize=address,undefined -fno-omit-frame-pointer"
cmake --build build-asan
ASAN_OPTIONS=detect_leaks=1 ctest --test-dir build-asan --output-on-failure

# Thread sanitizer needs its own build
cmake -S . -B build-tsan -G Ninja -DCMAKE_CXX_FLAGS="-fsanitize=thread -g"
cmake --build build-tsan && ctest --test-dir build-tsan --output-on-failure

# Static analysis and formatting
clang-tidy src/*.cpp -- -std=c++20 -Iinclude
clang-format --dry-run --Werror src/*.cpp include/**/*.hpp

# ABI comparison between releases
abidiff old/libapp.so.1 new/libapp.so.1
```

Compilation proves the translation units agree with the headers you gave them.
It does not prove the program is correct, that the ABI matches a prebuilt
dependency, or that the Windows binary runs. Test on each target platform.

## Sources

- ISO C++ working draft (eel.is) for normative language rules.
- cppreference for standard library signatures and feature availability.
- CMake documentation for target-based builds and exports.
- Clang documentation for sanitizers, `-ftime-trace` and static analysis.
- Microsoft Learn C++ documentation for MSVC flags, DLLs and the Windows ABI.

## Related

- `references/languages/c/c.md` — C ABI, POSIX and Win32 foundations.
- `references/languages/rust/rust.md` — ownership without a garbage collector, FFI.
- `references/engineering/tooling/build-systems.md` — CMake, Meson, Ninja and caching.
- `references/engineering/debugging/debugging.md` — sanitizers, debuggers and crash triage.
