// RUN: %clang_cc1 -triple riscv32 -target-feature +xcvalu -fclangir -emit-cir %s -o - | FileCheck %s --check-prefix=CIR
// RUN: %clang_cc1 -triple riscv32 -target-feature +xcvalu -fclangir -emit-llvm %s -o - | FileCheck %s --check-prefix=LLVM
// RUN: %clang_cc1 -triple riscv32 -target-feature +xcvalu -emit-llvm %s -o - | FileCheck %s --check-prefix=OGCG

#include <stdint.h>

// CIR-LABEL: @test_alu_addN(
// CIR: [[C:%.*]] = cir.const #cir.int<0> : !u32i
// CIR: cir.call_llvm_intrinsic "riscv.cv.alu.addN" [[A:%.*]], [[B:%.*]], [[C]] : (!s32i, !s32i, !u32i) -> !s32i
// CIR: cir.return %{{.*}} : !s32i

// LLVM-LABEL: @test_alu_addN(
// LLVM: call i32 @llvm.riscv.cv.alu.addN(i32 [[A:%.*]], i32 [[B:%.*]], i32 0)
// LLVM: ret i32

// OGCG-LABEL: @test_alu_addN(
// OGCG: call i32 @llvm.riscv.cv.alu.addN(i32 [[A:%.*]], i32 [[B:%.*]], i32 0)
// OGCG: ret i32

int test_alu_addN(int32_t a, int32_t b) {
  return __builtin_riscv_cv_alu_addN(a, b, 0);
}
