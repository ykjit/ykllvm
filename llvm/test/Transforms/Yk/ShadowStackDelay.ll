; RUN: llc -O0 -yk-shadow-stack -yk-insert-stackmaps -stop-after=yk-stackmaps < %s | FileCheck %s
; RUN: opt -passes='debugify,yk-shadow-stack,verify' -S %s | FileCheck %s --check-prefix=DBG
;
; Check that shadow stack address calculations are delayed as long until uses when possible.

declare void @llvm.lifetime.start.p0(ptr)

define i32 @main() {
  ret i32 0
}

define void @f(i1 %cond, ptr %other) {
; DBG-LABEL: define void @f(
; DBG: [[BASE:%.*]] = load ptr, ptr @shadowstack_0
; DBG: #dbg_value(ptr [[BASE]], {{![0-9]+}}, !DIExpression(DW_OP_plus_uconst, 8, DW_OP_stack_value)
; DBG: br i1 %cond
; CHECK-LABEL: define void @f(
; CHECK: [[BASE:%.*]] = load ptr, ptr @shadowstack_0
; CHECK: @llvm.experimental.stackmap(i64 [[#]], i32 0, i1 %cond, ptr %other, ptr [[BASE]])
; CHECK-NEXT: br i1 %cond, label %use, label %join
; CHECK: use:
; CHECK-NEXT: [[SLOT:%.*]] = getelementptr i8, ptr [[BASE]], i32 8
; CHECK: %p = phi ptr [ [[SLOT]], %use ], [ %other, %entry ]
entry:
  %first = alloca i64
  %slot = alloca i32
  store i64 0, ptr %first
  br i1 %cond, label %use, label %join

use:
  call void @llvm.lifetime.start.p0(ptr %slot)
  br label %join

join:
  %p = phi ptr [ %slot, %use ], [ %other, %entry ]
  store i32 1, ptr %p
  ret void
}

; Check that addresses calculated before uses don't break.
define void @early_gep() {
; CHECK-LABEL: define void @early_gep(
; CHECK: [[SLOT:%.*]] = getelementptr i8, ptr {{%.*}}, i32 8
; CHECK-NEXT: %field = getelementptr i8, ptr [[SLOT]], i64 4
entry:
  %first = alloca i64
  %slot = alloca i64
  %field = getelementptr i8, ptr %slot, i64 4
  store i64 0, ptr %first
  call void @llvm.lifetime.start.p0(ptr %slot)
  store i32 0, ptr %field
  ret void
}
