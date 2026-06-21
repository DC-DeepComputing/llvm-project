; RUN: opt -S -passes=reassociate < %s | FileCheck %s
; RUN: %python %S/Inputs/deep-select-chain.py 65536 > %t.deep.ll
; RUN: ulimit -s 8192 && opt -S -passes=reassociate < %t.deep.ll -o /dev/null
; REQUIRES: system-linux

define i32 @small_select_chain(i1 %p, i32 %a, i32 %b) {
; CHECK-LABEL: @small_select_chain(
; CHECK:       %s0 = select i1 %p, i32 %a, i32 %b
; CHECK-NEXT:  %s1 = select i1 %p, i32 %s0, i32 %b
; CHECK-NEXT:  %r = add i32 %s1, %a
; CHECK-NEXT:  ret i32 %r
;
  %s0 = select i1 %p, i32 %a, i32 %b
  %s1 = select i1 %p, i32 %s0, i32 %b
  %r = add i32 %s1, %a
  ret i32 %r
}
