// Test that calling a builtin library function (e.g. __builtin_hypotf) correctly
// looks up the real standard library declaration from an imported module or header
// and attaches attributes such as dllimport, even if the builtin is implicitly
// declared noexcept while the C standard library declaration lacks noexcept.

// RUN: rm -rf %t && mkdir %t
// RUN: split-file %s %t

// RUN: %clang_cc1 -triple x86_64-pc-windows-msvc -fdeclspec -fmodules -fimplicit-module-maps -fmodules-cache-path=%t/cache -I%t -emit-llvm %t/main.cpp -o - | FileCheck %s

// CHECK: declare dllimport float @hypotf(float noundef, float noundef)

//--- math.h
extern "C" __declspec(dllimport) float hypotf(float x, float y);

//--- module.modulemap
module Math {
  header "math.h"
}

//--- main.cpp
#include "math.h"

extern "C" float test_func(float x, float y) {
  return __builtin_hypotf(x, y);
}
