; A comdat whose name has no corresponding GlobalValue is valid on non-COFF
; targets but must be rejected on COFF, where the comdat name must resolve to
; an existing leader symbol.
; RUN: llvm-as %s -o /dev/null
; RUN: not opt -mtriple=x86_64-pc-win32 %s -o /dev/null 2>&1 | FileCheck %s

$missing_leader = comdat any
@assoc = global i32 0, comdat($missing_leader)

; CHECK: comdat symbol 'missing_leader' has no definition in module
