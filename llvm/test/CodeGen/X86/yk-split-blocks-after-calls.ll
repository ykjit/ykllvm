; RUN: llc -stop-after yk-splitblocksaftercalls --yk-split-blocks-after-calls --yk-no-calls-in-entryblocks < %s  | FileCheck %s
; RUN: llc -stop-after yk-stackmaps --yk-split-blocks-after-calls --yk-no-calls-in-entryblocks --yk-insert-stackmaps < %s | FileCheck %s --check-prefix=PROMOTE

; Check that the block in the main function containing two calls to foo, has
; been split after each of the calls.

; CHECK-LABEL: define dso_local i32 @main
; CHECK-NEXT: %2 = add nsw i32 %0, 1
; CHECK-NEXT: br label %3
; CHECK-LABEL: 3:
; CHECK-NEXT: %4 = call i32 @foo(i32 noundef %2)
; CHECK-NEXT: br label %5
; CHECK-LABEL: 5:
; CHECK-NEXT: %6 = add nsw i32 %0, 1
; CHECK-NEXT: %7 = call i32 @foo(i32 noundef %4)
; CHECK-NEXT: br label %8

@.str = private unnamed_addr constant [13 x i8] c"%d %d %d %d\0A\00", align 1

define dso_local i32 @foo(i32 noundef %0) #0 {
  %2 = add nsw i32 %0, 10
  ret i32 %2
}

declare i32 @printf(ptr noundef, ...) #2

define dso_local i32 @main(i32 noundef %0) #0 {
  %2 = add nsw i32 %0, 1
  %3 = call i32 @foo(i32 noundef %2)
  %4 = add nsw i32 %0, 1
  %5 = call i32 @foo(i32 noundef %3)
  ret i32 0
}

attributes #0 = { noinline nounwind optnone uwtable "frame-pointer"="all" "min-legal-vector-width"="0" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="x86-64" "target-features"="+cx8,+fxsr,+mmx,+sse,+sse2,+x87" "tune-cpu"="generic" }
attributes #1 = { nocallback nofree nosync nounwind speculatable willreturn memory(none) }
attributes #2 = { "frame-pointer"="all" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="x86-64" "target-features"="+cx8,+fxsr,+mmx,+sse,+sse2,+x87" "tune-cpu"="generic" }

declare i1 @yk_is_interpreting()

; yk_is_interpreting() is allowed within a machine-level basic block.
; CHECK-LABEL: define i32 @state_query(
; CHECK: %mode = call i1 @yk_is_interpreting()
; CHECK-NEXT: br i1 %mode, label %interp, label %trace
; CHECK: %v = call i32 @foo(
; CHECK-NEXT: br label
define i32 @state_query(i32 %x) #0 {
  %mode = call i1 @yk_is_interpreting()
  br i1 %mode, label %interp, label %trace
interp:
  %v = call i32 @foo(i32 %x)
  ret i32 %v
trace:
  ret i32 %x
}

declare i32 @__yk_promote_c_int(i32)
declare ptr @__yk_promote_ptr(ptr)
declare i64 @__yk_promote_code_id(i64)

; Value and code-ID promotions keep their recovery stack maps in the block.
; PROMOTE-LABEL: define i32 @promotion_calls(
; PROMOTE: %pv = call i32 @__yk_promote_c_int(i32 %v)
; PROMOTE-NEXT: call void (i64, i32, ...) @llvm.experimental.stackmap({{.*}}i32 %pv)
; PROMOTE-NEXT: %pp = call ptr @__yk_promote_ptr(ptr %p)
; PROMOTE-NEXT: call void (i64, i32, ...) @llvm.experimental.stackmap
; PROMOTE-NEXT: %pc = call i64 @__yk_promote_code_id(i64 %code)
; PROMOTE-NEXT: call void (i64, i32, ...) @llvm.experimental.stackmap
; PROMOTE-NEXT: %r = call i32 @foo(i32 %pv)
; PROMOTE-NEXT: call void (i64, i32, ...) @llvm.experimental.stackmap
; PROMOTE-NEXT: br label
define i32 @promotion_calls(i32 %v, ptr %p, i64 %code) #0 {
entry:
  br label %body
body:
  %pv = call i32 @__yk_promote_c_int(i32 %v)
  %pp = call ptr @__yk_promote_ptr(ptr %p)
  %pc = call i64 @__yk_promote_code_id(i64 %code)
  %r = call i32 @foo(i32 %pv)
  ret i32 %r
}
