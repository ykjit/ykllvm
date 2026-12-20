; RUN: opt --passes=yk-module-clone -S < %s | llc --yk-outline-untraceable -print-after=yk-outline-untraceable -o /dev/null 2>&1 | FileCheck %s

; Check that OutlineUntraceable makes traceable functions which aren't
; address-taken call their opt clone when we're not tracing.

; CHECK-LABEL: define i32 @f(i32 %x)
; CHECK-NEXT: %a = alloca i32
; CHECK-NEXT: %tracing_state = load i8, ptr @__yk_thread_tracing_state
; CHECK-NEXT: %not_tracing = icmp eq i8 %tracing_state, 0
; CHECK-NEXT: br i1 %not_tracing, label %not_tracing{{.*}}, label %orig_body
; CHECK: not_tracing{{.*}}:
; CHECK-NEXT: %{{.*}} = tail call i32 @__yk_opt_f(i32 %x) #[[NOINLINE:[0-9]+]]
; CHECK-NEXT: ret i32
; CHECK: orig_body:
; CHECK-NEXT: store i32 %x, ptr %a

; The control point function is never dispatched.
; CHECK-LABEL: define void @main(
; CHECK-NOT: __yk_opt_main
; CHECK: ret void

; CHECK: attributes #[[NOINLINE]] = {{{.*}}noinline

define i32 @f(i32 %x) {
  %a = alloca i32
  store i32 %x, ptr %a
  %v = load i32, ptr %a
  %result = add i32 %v, 2
  ret i32 %result
}

declare void @yk_mt_control_point(ptr, ptr)

define void @main(ptr %mt, ptr %loc) {
  call void @yk_mt_control_point(ptr %mt, ptr %loc)
  %result = call i32 @f(i32 1)
  ret void
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"wchar_size", i32 4}
