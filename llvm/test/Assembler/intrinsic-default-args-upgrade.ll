; Verify that AutoUpgrade fills in missing trailing arguments of intrinsic
; calls from the default values declared via DefaultValue in TableGen.
;
; RUN: rm -rf %t && split-file %s %t
; RUN: opt -S < %t/single-val.ll          | FileCheck %t/single-val.ll
; RUN: opt -S < %t/explicit-preserved.ll  | FileCheck %t/explicit-preserved.ll
; RUN: opt -S < %t/multiple-trailing.ll    | FileCheck %t/multiple-trailing.ll
; RUN: opt -S < %t/partial-fill.ll         | FileCheck %t/partial-fill.ll
; RUN: opt -S < %t/nanosleep.ll            | FileCheck %t/nanosleep.ll
; RUN: opt -S < %t/cp-async-bulk.ll        | FileCheck %t/cp-async-bulk.ll
; RUN: opt -S < %t/move-i32.ll             | FileCheck %t/move-i32.ll
; RUN: opt -S < %t/tcgen05-fence.ll        | FileCheck %t/tcgen05-fence.ll

;--- single-val.ll
; A single missing trailing argument is filled with its default (255).
declare i32 @llvm.nvvm.test.add3(i32, i32, i32)

define i32 @test_default_single_val(i32 %a, i32 %b, i32 %c) {
entry:
  %r = call i32 @llvm.nvvm.test.add3(i32 %a, i32 %b, i32 %c)
  ret i32 %r
}
; CHECK-LABEL: @test_default_single_val
; CHECK: call i32 @llvm.nvvm.test.add3(i32 %a, i32 %b, i32 %c, i32 255)

;--- explicit-preserved.ll
; An explicitly-passed value must never be overridden by the default.
declare i32 @llvm.nvvm.test.add3(i32, i32, i32, i32)

define i32 @test_explicit_value_preserved(i32 %a, i32 %b, i32 %c) {
entry:
  %r = call i32 @llvm.nvvm.test.add3(i32 %a, i32 %b, i32 %c, i32 42)
  ret i32 %r
}
; CHECK-LABEL: @test_explicit_value_preserved
; CHECK: call i32 @llvm.nvvm.test.add3(i32 %a, i32 %b, i32 %c, i32 42)

;--- multiple-trailing.ll
; Two missing trailing arguments are both filled (i64 50, i32 14).
declare i32 @llvm.nvvm.test.add4(i32, i32, i32, i32)

define i32 @test_multiple_trailing_defaults(i32 %a, i32 %b, i32 %c, i32 %d) {
entry:
  %r = call i32 @llvm.nvvm.test.add4(i32 %a, i32 %b, i32 %c, i32 %d)
  ret i32 %r
}
; CHECK-LABEL: @test_multiple_trailing_defaults
; CHECK: call i32 @llvm.nvvm.test.add4(i32 %a, i32 %b, i32 %c, i32 %d, i64 50, i32 14)

;--- partial-fill.ll
; Arg[4] is passed explicitly (i64 99) and kept; only arg[5] (i32 14) is filled.
declare i32 @llvm.nvvm.test.add4(i32, i32, i32, i32, i64)

define i32 @test_partial_fill(i32 %a, i32 %b, i32 %c, i32 %d) {
entry:
  %r = call i32 @llvm.nvvm.test.add4(i32 %a, i32 %b, i32 %c, i32 %d, i64 99)
  ret i32 %r
}
; CHECK-LABEL: @test_partial_fill
; CHECK: call i32 @llvm.nvvm.test.add4(i32 %a, i32 %b, i32 %c, i32 %d, i64 99, i32 14)

;--- nanosleep.ll
; Void-returning intrinsic; missing i1 argument defaults to false.
declare void @llvm.nvvm.nanosleep.dummy(i32)

define void @test_nanosleep_dummy(i32 %ns) {
entry:
  call void @llvm.nvvm.nanosleep.dummy(i32 %ns)
  ret void
}
; CHECK-LABEL: @test_nanosleep_dummy
; CHECK: call void @llvm.nvvm.nanosleep.dummy(i32 %ns, i1 false)

;--- cp-async-bulk.ll
; Void-returning intrinsic; missing i1 argument defaults to false.
declare void @llvm.nvvm.cp.async.bulk.wait.group.dummy(i32)

define void @test_cp_async_bulk_wait_group_dummy(i32 %n) {
entry:
  call void @llvm.nvvm.cp.async.bulk.wait.group.dummy(i32 %n)
  ret void
}
; CHECK-LABEL: @test_cp_async_bulk_wait_group_dummy
; CHECK: call void @llvm.nvvm.cp.async.bulk.wait.group.dummy(i32 %n, i1 false)

;--- move-i32.ll
; Value-returning intrinsic; missing i64 argument defaults to 99.
declare i32 @llvm.nvvm.move.i32.dummy(i32)

define i32 @test_move_i32_dummy(i32 %a) {
entry:
  %r = call i32 @llvm.nvvm.move.i32.dummy(i32 %a)
  ret i32 %r
}
; CHECK-LABEL: @test_move_i32_dummy
; CHECK: call i32 @llvm.nvvm.move.i32.dummy(i32 %a, i64 99)

;--- tcgen05-fence.ll
; Missing i1 argument at index 2 defaults to false.
declare void @llvm.nvvm.tcgen05.fence.dummy(i32, i32)

define void @test_tcgen05_fence_dummy(i32 %flags, i32 %token) {
entry:
  call void @llvm.nvvm.tcgen05.fence.dummy(i32 %flags, i32 %token)
  ret void
}
; CHECK-LABEL: @test_tcgen05_fence_dummy
; CHECK: call void @llvm.nvvm.tcgen05.fence.dummy(i32 %flags, i32 %token, i1 false)
