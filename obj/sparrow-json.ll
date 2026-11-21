; Ada83 Compiler Output
; A check's raise arm is the exceptional one (RM 11.1); a null loop
; range (RM 5.5), a polled select (RM 9.7.1) and a pending abort
; (RM 9.10) are merely lopsided. These are the only weights the front
; end claims to know.
!0 = !{!"branch_weights", i32 1, i32 2000}
!1 = !{!"branch_weights", i32 2000, i32 1}
!5 = !{!"branch_weights", i32 1, i32 10}
!6 = !{!"branch_weights", i32 10, i32 1}
declare i32 @memcmp (ptr, ptr, i64)
declare void @exit (i32)
declare ptr @malloc (i64)
declare void @free (ptr)
declare i32 @printf (ptr, ...)
declare i64 @strlen (ptr nocapture)
declare double @strtod (ptr readonly, ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i64 @syscall (i64, ...)
declare i64 @sysconf (i32)
declare i32 @getrlimit (i32, ptr)
declare i32 @clock_gettime (i32, ptr)
declare i32 @pthread_join (ptr, ptr)
declare i32 @pthread_mutex_lock (ptr)
declare i32 @pthread_mutex_trylock (ptr)
declare i32 @pthread_mutex_unlock (ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.stackrestore.p0 (ptr)
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
; ---- Float'VALUE: strip underlines, then strtod ----
define linkonce_odr double @__ada_float_value({ptr, ptr} %str) uwtable {
entry:
  %data = extractvalue {ptr, ptr} %str, 0
  %str_bptr = extractvalue {ptr, ptr} %str, 1
  %fv_low_gep = getelementptr { i32, i32 }, ptr %str_bptr, i32 0, i32 0
  %fv_low = load i32, ptr %fv_low_gep
  %fv_high_gep = getelementptr { i32, i32 }, ptr %str_bptr, i32 0, i32 1
  %fv_high = load i32, ptr %fv_high_gep
  %fv_span = sub i32 %fv_high, %fv_low
  %fv_len = add i32 %fv_span, 1
  %fv_len64 = sext i32 %fv_len to i64
  %fv_cap = add i64 %fv_len64, 1
  %fv_buf = alloca i8, i64 %fv_cap
  br label %fv_cl
fv_cl:
  %fv_i = phi i64 [ 0, %entry ], [ %fv_ni, %fv_cont ]
  %fv_j = phi i64 [ 0, %entry ], [ %fv_nj, %fv_cont ]
  %fv_d = icmp sge i64 %fv_i, %fv_len64
  br i1 %fv_d, label %fv_clend, label %fv_body
fv_body:
  %fv_sp = getelementptr inbounds i8, ptr %data, i64 %fv_i
  %fv_c = load i8, ptr %fv_sp
  %fv_us = icmp eq i8 %fv_c, 95
  br i1 %fv_us, label %fv_cont, label %fv_store
fv_store:
  %fv_dp = getelementptr inbounds i8, ptr %fv_buf, i64 %fv_j
  store i8 %fv_c, ptr %fv_dp
  %fv_j1 = add nuw nsw i64 %fv_j, 1
  br label %fv_cont
fv_cont:
  %fv_nj = phi i64 [ %fv_j1, %fv_store ], [ %fv_j, %fv_body ]
  %fv_ni = add nuw nsw i64 %fv_i, 1
  br label %fv_cl
fv_clend:
  %fv_tp = getelementptr inbounds i8, ptr %fv_buf, i64 %fv_j
  store i8 0, ptr %fv_tp
  %fv_ep = alloca ptr
  %result = call double @strtod(ptr %fv_buf, ptr %fv_ep)
  %fv_end = load ptr, ptr %fv_ep
  %fv_moved = icmp ne ptr %fv_end, %fv_buf
  br i1 %fv_moved, label %fv_trail, label %fv_bad
fv_trail:
  %fv_cur = phi ptr [ %fv_end, %fv_clend ], [ %fv_next, %fv_tadv ]
  %fv_tc = load i8, ptr %fv_cur
  %fv_nul = icmp eq i8 %fv_tc, 0
  br i1 %fv_nul, label %fv_good, label %fv_tsp
fv_tsp:
  %fv_sp2 = icmp eq i8 %fv_tc, 32
  %fv_ht = icmp eq i8 %fv_tc, 9
  %fv_bl = or i1 %fv_sp2, %fv_ht
  br i1 %fv_bl, label %fv_tadv, label %fv_bad
fv_tadv:
  %fv_next = getelementptr inbounds i8, ptr %fv_cur, i64 1
  br label %fv_trail
fv_bad:
  %fv_exc = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %fv_exc)
  unreachable
fv_good:
  ret double %result
}

; ---- "**": square-and-multiply, checked, wrapping and reduced ----
define linkonce_odr i64 @__ada_integer_pow (i64 %base, i64 %exp) uwtable {
entry:
  %negative = icmp slt i64 %exp, 0
  br i1 %negative, label %no_value, label %start
no_value:  ; a negative exponent has no integer value
  %exc_negative = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %exc_negative)
  unreachable
start:
  %is_zero = icmp eq i64 %exp, 0
  br i1 %is_zero, label %ret_one, label %loop
ret_one:
  ret i64 1
loop:
  %result = phi i64 [ 1, %start ], [ %squared, %step ]
  %b = phi i64 [ %base, %start ], [ %next_b, %step ]
  %e = phi i64 [ %exp, %start ], [ %next_e, %step ]
  %low_bit = and i64 %e, 1
  %odd = icmp ne i64 %low_bit, 0
  br i1 %odd, label %multiply, label %square
multiply:
  %pair_r = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %result, i64 %b)
  %product = extractvalue {i64, i1} %pair_r, 0
  %over_r = extractvalue {i64, i1} %pair_r, 1
  br i1 %over_r, label %overflow, label %square
square:
  %squared = phi i64 [ %result, %loop ], [ %product, %multiply ]
  %next_e = lshr i64 %e, 1
  %spent = icmp eq i64 %next_e, 0
  br i1 %spent, label %exit, label %step
step:
  %pair_b = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %b, i64 %b)
  %next_b = extractvalue {i64, i1} %pair_b, 0
  %over_b = extractvalue {i64, i1} %pair_b, 1
  br i1 %over_b, label %overflow, label %loop
overflow:
  %exc_overflow = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %exc_overflow)
  unreachable
exit:
  ret i64 %squared
}

; Runtime globals; no thread-local here is general-dynamic, so none
; of them costs a __tls_get_addr call
@__all_tasks = linkonce_odr global ptr null
; online cores as __ada_tasking_init found them, 0 where the host
; does not say; spun task threads, raised once a thread is running
; and lowered by whichever join claims its identifier.  Both are
; advice to __ada_spin_budget and nothing reads them for a decision
; that has to be right, so a stale read only mistunes one spin.
@__ada_spin_cores = linkonce_odr global i32 0
@__ada_task_threads = linkonce_odr global i32 0
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
@__master_chain = linkonce_odr thread_local(initialexec) global ptr null
; retired master records, reusable by this thread; enter and release
; both run on the owning task's thread, so no lock guards this list
@__master_free = linkonce_odr thread_local(initialexec) global ptr null
; retired task control blocks, reusable by this thread; created and
; reclaimed by the master's owner, so no lock guards this list either
@__tcb_free = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
define linkonce_odr void @__ada_rt_thread_join(ptr %tid) {
  %_j = call i32 @pthread_join(ptr %tid, ptr null)
  ret void
}
define linkonce_odr i64 @__ada_rt_now_us() nounwind willreturn {
  %ts = alloca [16 x i8], align 8
  %_r = call i32 @clock_gettime(i32 0, ptr %ts)
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  %sec = load i64, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  %ns = load i64, ptr %nsp
  %s_us = mul i64 %sec, 1000000
  %ns_us = sdiv i64 %ns, 1000
  %us = add i64 %s_us, %ns_us
  ret i64 %us
}
; RM 13.2: what a collection no length clause bounds may hold -- a
; sixty-fourth of the memory the machine says it has, so sixty-four
; such collections fit it, or 256 MiB where the machine will not say
define linkonce_odr i64 @__ada_collection_default_bytes() nounwind noinline cold {
entry:
  %pages = call i64 @sysconf(i32 85)  ; _SC_PHYS_PAGES
  %page = call i64 @sysconf(i32 30)  ; _SC_PAGESIZE
  %counted = icmp sgt i64 %pages, 0
  %sized = icmp sgt i64 %page, 0
  %told = and i1 %counted, %sized
  %product = mul i64 %pages, %page
  %total = select i1 %told, i64 %product, i64 0
  %known = icmp sgt i64 %total, 0
  %share = sdiv i64 %total, 64
  %default = select i1 %known, i64 %share, i64 268435456
  ret i64 %default
}
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__exc.tasking_error    = linkonce_odr constant [14 x i8] c"TASKING_ERROR\00"
; ---- What a collection may hold (RM 11.1, RM 13.2) ----
; the reservation is what the collection may hold: what its length
; clause states, or the machine's default, settled on the first ask.
; A stated -1 less what is taken is a number no collection reaches
define linkonce_odr i64 @__ada_collection_spare(ptr %pool) nounwind {
entry:
  %reservation = getelementptr inbounds i8, ptr %pool, i64 560
  %stated = load i64, ptr %reservation
  %unset = icmp eq i64 %stated, 0
  br i1 %unset, label %settle, label %measure
settle:
  %default = call i64 @__ada_collection_default_bytes()
  store i64 %default, ptr %reservation
  br label %measure
measure:
  %bound = phi i64 [ %stated, %entry ], [ %default, %settle ]
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %spare = sub i64 %bound, %taken
  ret i64 %spare
}

define linkonce_odr void @__ada_collection_adjust(ptr %pool, i64 %delta) nounwind {
entry:
  %held = getelementptr inbounds i8, ptr %pool, i64 552
  %taken = load i64, ptr %held
  %after = add i64 %taken, %delta
  store i64 %after, ptr %held
  ret void
}

; ---- Collection pools (RM 4.8): size classes, a chain of chunks ----
@__ada_tasks_started = linkonce_odr global i8 0
; every byte a pool holds stays reachable from the chunk chain, so a
; pool that grows is a pool that is being used, never one that leaks --
; and the chunk is the only granularity the collection is counted at,
; which is why the count can afford to ask the machine how large it is
define linkonce_odr ptr @__ada_pool_extend(ptr %pool, i64 %block) nounwind {
entry:
  %least = add i64 %block, 16
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %short = icmp ult i64 %spare, %least
  br i1 %short, label %none, label %room
room:
  %plan = getelementptr inbounds i8, ptr %pool, i64 536
  %planned = load i64, ptr %plan
  %fresh = icmp eq i64 %planned, 0
  %seeded = select i1 %fresh, i64 4096, i64 %planned
  %over = icmp ugt i64 %seeded, 1048576
  %capped = select i1 %over, i64 1048576, i64 %seeded
  %tight = icmp ult i64 %capped, %least
  %sized = select i1 %tight, i64 %least, i64 %capped
  %greedy = icmp ugt i64 %sized, %spare
  %wanted = select i1 %greedy, i64 %spare, i64 %sized
  %chunk = call ptr @malloc (i64 %wanted)
  %refused = icmp eq ptr %chunk, null
  br i1 %refused, label %retry, label %adopt
retry:
  %minimal = call ptr @malloc (i64 %least)
  %exhausted = icmp eq ptr %minimal, null
  br i1 %exhausted, label %none, label %adopt
none:
  ret ptr null
adopt:
  %taken = phi ptr [ %chunk, %room ], [ %minimal, %retry ]
  %span = phi i64 [ %wanted, %room ], [ %least, %retry ]
  call void @__ada_collection_adjust(ptr %pool, i64 %span)
  %chain = getelementptr inbounds i8, ptr %pool, i64 528
  %older = load ptr, ptr %chain
  store ptr %older, ptr %taken  ; chunk header: the chunk before it
  store ptr %taken, ptr %chain
  %payload = getelementptr inbounds i8, ptr %taken, i64 16
  %second = getelementptr inbounds i8, ptr %payload, i64 %block
  %bump = getelementptr inbounds i8, ptr %pool, i64 512
  store ptr %second, ptr %bump
  %limit = getelementptr inbounds i8, ptr %taken, i64 %span
  %edge = getelementptr inbounds i8, ptr %pool, i64 520
  store ptr %limit, ptr %edge
  %doubled = shl i64 %span, 1
  store i64 %doubled, ptr %plan
  ret ptr %payload
}

; The slow half, kept out of line so the fast half needs no frame: one
; more chunk, or the RM 11.1 STORAGE_ERROR for a collection that cannot
; grow.  Two tasks that arrive here together each get a chunk and the
; loser's remainder is only unused, never unreachable -- it is chained.
define linkonce_odr noalias ptr @__ada_pool_grow(ptr %pool, i64 %block) uwtable noinline cold {
entry:
  %lock.grow = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.grow = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.grow = icmp ne i8 %shared.grow, 0
  br i1 %guarded.grow, label %spin.grow, label %held.grow
spin.grow:
  %was.grow = atomicrmw xchg ptr %lock.grow, i32 1 acquire, align 4
  %busy.grow = icmp ne i32 %was.grow, 0
  br i1 %busy.grow, label %spin.grow, label %held.grow
held.grow:
  %made = call ptr @__ada_pool_extend(ptr %pool, i64 %block)
  br i1 %guarded.grow, label %unlock.grow, label %answer
unlock.grow:
  store atomic i32 0, ptr %lock.grow release, align 4
  br label %answer
answer:
  %refused = icmp eq ptr %made, null
  br i1 %refused, label %exhausted, label %done
done:
  ret ptr %made
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; A request up to the largest class takes a block of its class, from
; the free list of the class or carved from the chunk; a larger one
; is its own malloc on the pool list of large blocks, so every byte
; of the collection stays reachable from the pool that reclaims it.
; The caller gives free the size it gave here, so the class is found
; again without a header on the block.
define linkonce_odr noalias ptr @__ada_pool_allocate(ptr %pool, i64 %size) uwtable {
entry:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %classed, label %large
classed:
  %none = icmp eq i64 %size, 0
  %least = select i1 %none, i64 1, i64 %size
  %under = sub i64 %least, 1
  %class = lshr i64 %under, 4
  %list = getelementptr inbounds ptr, ptr %pool, i64 %class  ; the free list of the class
  %steps = add i64 %class, 1
  %block = shl i64 %steps, 4  ; the class block
  %lock.get = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.get = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.get = icmp ne i8 %shared.get, 0
  br i1 %guarded.get, label %spin.get, label %held.get
spin.get:
  %was.get = atomicrmw xchg ptr %lock.get, i32 1 acquire, align 4
  %busy.get = icmp ne i32 %was.get, 0
  br i1 %busy.get, label %spin.get, label %held.get
held.get:
  %head = load ptr, ptr %list
  %recycled = icmp ne ptr %head, null
  br i1 %recycled, label %reuse, label %carve
reuse:
  %behind = load ptr, ptr %head  ; the link lives in the free block
  %live = getelementptr inbounds i8, ptr %head, i64 8
  store i64 0, ptr %live  ; recycled: no longer a free block
  store ptr %behind, ptr %list
  br label %release
carve:
  %at = getelementptr inbounds i8, ptr %pool, i64 512
  %here = load ptr, ptr %at
  %end = getelementptr inbounds i8, ptr %pool, i64 520
  %stop = load ptr, ptr %end
  %past = getelementptr i8, ptr %here, i64 %block
  %room = icmp ule ptr %past, %stop
  br i1 %room, label %take, label %spent
take:
  store ptr %past, ptr %at
  br label %release
release:
  %got = phi ptr [ %head, %reuse ], [ %here, %take ]
  br i1 %guarded.get, label %unlock.get, label %done
unlock.get:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %done
done:
  ret ptr %got
spent:
  br i1 %guarded.get, label %unlock.spent, label %empty
unlock.spent:
  store atomic i32 0, ptr %lock.get release, align 4
  br label %empty
empty:
  %grown = call ptr @__ada_pool_grow(ptr %pool, i64 %block)
  ret ptr %grown
large:
  %whole = call ptr @__ada_pool_allocate_large(ptr %pool, i64 %size)
  ret ptr %whole
}

define linkonce_odr noalias ptr @__ada_pool_allocate_large(ptr %pool, i64 %size) uwtable noinline {
entry:
  %whole = add i64 %size, 16
  %node = call ptr @malloc (i64 %whole)
  %refused = icmp eq ptr %node, null
  br i1 %refused, label %exhausted, label %weigh
weigh:
  %lock.link = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.link = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.link = icmp ne i8 %shared.link, 0
  br i1 %guarded.link, label %spin.link, label %held.link
spin.link:
  %was.link = atomicrmw xchg ptr %lock.link, i32 1 acquire, align 4
  %busy.link = icmp ne i32 %was.link, 0
  br i1 %busy.link, label %spin.link, label %held.link
held.link:
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %over = icmp ugt i64 %whole, %spare
  br i1 %over, label %refuse, label %charge
charge:
  call void @__ada_collection_adjust(ptr %pool, i64 %whole)
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  %first = load ptr, ptr %large
  store ptr %first, ptr %node  ; the next large block
  %back = getelementptr inbounds i8, ptr %node, i64 8
  store ptr null, ptr %back  ; the one before it
  %some = icmp ne ptr %first, null
  br i1 %some, label %point, label %head
point:
  %behind = getelementptr inbounds i8, ptr %first, i64 8
  store ptr %node, ptr %behind
  br label %head
head:
  store ptr %node, ptr %large
  br i1 %guarded.link, label %unlock.link, label %linked
unlock.link:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %linked
linked:
  %payload = getelementptr inbounds i8, ptr %node, i64 16
  ret ptr %payload
refuse:
  br i1 %guarded.link, label %unlock.refuse, label %refused.large
unlock.refuse:
  store atomic i32 0, ptr %lock.link release, align 4
  br label %refused.large
refused.large:
  call void @free (ptr %node)
  br label %exhausted
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_pool_free(ptr %pool, ptr %block, i64 %size) uwtable {
entry:
  %absent = icmp eq ptr %block, null
  br i1 %absent, label %done, label %sized
sized:
  %small = icmp ule i64 %size, 1024
  br i1 %small, label %guard, label %large
guard:
  %mark = getelementptr inbounds i8, ptr %block, i64 8
  %stale = load i64, ptr %mark
  %twice = icmp eq i64 %stale, -5933422213868888189
  br i1 %twice, label %erroneous, label %push
push:
  %none.put = icmp eq i64 %size, 0
  %least.put = select i1 %none.put, i64 1, i64 %size
  %under.put = sub i64 %least.put, 1
  %class.put = lshr i64 %under.put, 4
  %list.put = getelementptr inbounds ptr, ptr %pool, i64 %class.put  ; the free list of the class
  %steps.put = add i64 %class.put, 1
  %block.put = shl i64 %steps.put, 4  ; the class block
  %lock.put = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.put = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.put = icmp ne i8 %shared.put, 0
  br i1 %guarded.put, label %spin.put, label %held.put
spin.put:
  %was.put = atomicrmw xchg ptr %lock.put, i32 1 acquire, align 4
  %busy.put = icmp ne i32 %was.put, 0
  br i1 %busy.put, label %spin.put, label %held.put
held.put:
  %head = load ptr, ptr %list.put
  store ptr %head, ptr %block
  store i64 -5933422213868888189, ptr %mark  ; freed
  store ptr %block, ptr %list.put
  br i1 %guarded.put, label %unlock.put, label %pushed
unlock.put:
  store atomic i32 0, ptr %lock.put release, align 4
  br label %pushed
pushed:
  ret void
large:
  call void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size)
  br label %done
done:
  ret void
erroneous:
  %e = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

define linkonce_odr void @__ada_pool_free_large(ptr %pool, ptr %block, i64 %size) nounwind noinline {
entry:
  %node = getelementptr inbounds i8, ptr %block, i64 -16
  %whole = add i64 %size, 16
  %lock.cut = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.cut = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.cut = icmp ne i8 %shared.cut, 0
  br i1 %guarded.cut, label %spin.cut, label %held.cut
spin.cut:
  %was.cut = atomicrmw xchg ptr %lock.cut, i32 1 acquire, align 4
  %busy.cut = icmp ne i32 %was.cut, 0
  br i1 %busy.cut, label %spin.cut, label %held.cut
held.cut:
  %next = load ptr, ptr %node
  %back = getelementptr inbounds i8, ptr %node, i64 8
  %prev = load ptr, ptr %back
  %leading = icmp eq ptr %prev, null
  br i1 %leading, label %behead, label %bridge
behead:
  %large = getelementptr inbounds i8, ptr %pool, i64 568
  store ptr %next, ptr %large
  br label %rejoin
bridge:
  store ptr %next, ptr %prev
  br label %rejoin
rejoin:
  %trailing = icmp ne ptr %next, null
  br i1 %trailing, label %relink, label %credit
relink:
  %ahead = getelementptr inbounds i8, ptr %next, i64 8
  store ptr %prev, ptr %ahead
  br label %credit
credit:
  %refund = sub i64 0, %whole
  call void @__ada_collection_adjust(ptr %pool, i64 %refund)
  br i1 %guarded.cut, label %unlock.cut, label %cut.done
unlock.cut:
  store atomic i32 0, ptr %lock.cut release, align 4
  br label %cut.done
cut.done:
  call void @free (ptr %node)
  ret void
}

@__stk_anchor = linkonce_odr thread_local(initialexec) global i64 0
@__stk_limit  = linkonce_odr thread_local(initialexec) global i64 0
; stack probe, slow path: establishes @__stack_floor
define linkonce_odr void @__ada_stack_check(i64 %size) uwtable noinline cold {
entry:
  %here_p = alloca i8
  %here = ptrtoint ptr %here_p to i64
  %a0 = load i64, ptr @__stk_anchor
  %fresh = icmp eq i64 %a0, 0
  br i1 %fresh, label %anchor, label %limit
anchor:
  store i64 %here, ptr @__stk_anchor
  br label %limit
limit:
  %a = phi i64 [%here, %anchor], [%a0, %entry]
  %l0 = load i64, ptr @__stk_limit
  %nolim = icmp eq i64 %l0, 0
  br i1 %nolim, label %query, label %check
query:
  %rl = alloca [2 x i64]
  %rc = call i32 @getrlimit(i32 3, ptr %rl)  ; RLIMIT_STACK
  %rc_ok = icmp eq i32 %rc, 0
  %cur = load i64, ptr %rl
  %inf = icmp eq i64 %cur, -1  ; RLIM_INFINITY
  %l1 = select i1 %inf, i64 1099511627776, i64 %cur  ; unlimited: 1 TiB
  %l2 = select i1 %rc_ok, i64 %l1, i64 8388608  ; unqueryable: 8 MiB
  store i64 %l2, ptr @__stk_limit
  br label %check
check:
  %l = phi i64 [%l2, %query], [%l0, %limit]
  %usable = sub i64 %l, 262144  ; limit less the safety margin
  %floor = sub i64 %a, %usable
  store i64 %floor, ptr @__stack_floor  ; publish for the fast half
  %reach = sub i64 %here, %size
  %room = icmp ugt i64 %reach, %floor
  br i1 %room, label %done, label %raise
done:
  ret void
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; The secondary stack: one per task, four thread-local words
@__ss_first = linkonce_odr thread_local(initialexec) global ptr null
@__ss_chunk = linkonce_odr thread_local(initialexec) global ptr null
@__ss_top   = linkonce_odr thread_local(initialexec) global i64 0
@__ss_limit = linkonce_odr thread_local(initialexec) global i64 0

; chunk header: { ptr next; i64 capacity }; capacity doubles, capped
define linkonce_odr ptr @__ada_ss_chunk_new(ptr %previous, i64 %need) uwtable {
entry:
  %have_previous = icmp ne ptr %previous, null
  br i1 %have_previous, label %inherit, label %initial
inherit:
  %previous_next = load ptr, ptr %previous
  %previous_capacity_slot = getelementptr inbounds i8, ptr %previous, i64 8
  %previous_capacity = load i64, ptr %previous_capacity_slot
  %doubled = shl i64 %previous_capacity, 1
  %over_cap = icmp ugt i64 %doubled, 8388608
  %bounded = select i1 %over_cap, i64 8388608, i64 %doubled
  br label %size
initial:
  br label %size
size:
  %next = phi ptr [ null, %initial ], [ %previous_next, %inherit ]
  %wanted = phi i64 [ 16384, %initial ], [ %bounded, %inherit ]
  %tight = icmp ult i64 %wanted, %need
  %capacity = select i1 %tight, i64 %need, i64 %wanted
  %bytes = add i64 %capacity, 16
  %chunk = call ptr @malloc (i64 %bytes)
  %failed = icmp eq ptr %chunk, null
  br i1 %failed, label %raise, label %fill
fill:
  store ptr %next, ptr %chunk
  %capacity_slot = getelementptr inbounds i8, ptr %chunk, i64 8
  store i64 %capacity, ptr %capacity_slot
  br i1 %have_previous, label %link, label %head
link:
  store ptr %chunk, ptr %previous
  br label %done
head:
  store ptr %chunk, ptr @__ss_first
  br label %done
done:
  ret ptr %chunk
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; cold path: scan chunks for one large enough, else allocate
define linkonce_odr ptr @__ada_ss_extend(i64 %need) noinline uwtable {
entry:
  %current = load ptr, ptr @__ss_chunk
  %stack_is_empty = icmp eq ptr %current, null
  br i1 %stack_is_empty, label %from_head, label %from_current
from_head:
  %head = load ptr, ptr @__ss_first
  br label %scan
from_current:
  %after_current = load ptr, ptr %current
  br label %scan
scan:
  %cursor = phi ptr [ %head, %from_head ], [ %after_current, %from_current ], [ %after_cursor, %too_small ]
  %tail = phi ptr [ null, %from_head ], [ %current, %from_current ], [ %cursor, %too_small ]
  %exhausted = icmp eq ptr %cursor, null
  br i1 %exhausted, label %create, label %measure
measure:
  %cursor_capacity_slot = getelementptr inbounds i8, ptr %cursor, i64 8
  %cursor_capacity = load i64, ptr %cursor_capacity_slot
  %roomy = icmp uge i64 %cursor_capacity, %need
  br i1 %roomy, label %adopt, label %too_small
too_small:
  %after_cursor = load ptr, ptr %cursor
  br label %scan
create:
  %made = call ptr @__ada_ss_chunk_new(ptr %tail, i64 %need)
  br label %adopt
adopt:
  %target = phi ptr [ %cursor, %measure ], [ %made, %create ]
  store ptr %target, ptr @__ss_chunk
  %target_capacity_slot = getelementptr inbounds i8, ptr %target, i64 8
  %target_capacity = load i64, ptr %target_capacity_slot
  %target_payload = getelementptr inbounds i8, ptr %target, i64 16
  %target_base = ptrtoint ptr %target_payload to i64
  %target_limit = add i64 %target_base, %target_capacity
  store i64 %target_limit, ptr @__ss_limit
  %end = add i64 %target_base, %need
  store i64 %end, ptr @__ss_top
  ret ptr %target_payload
}

; fast path allocation; a zero-byte request still gets one cell
define linkonce_odr ptr @__ada_sec_stack_alloc(i64 %size) uwtable {
entry:
  %padded = add i64 %size, 7
  %rounded = and i64 %padded, -8
  %is_empty_request = icmp eq i64 %rounded, 0
  %need = select i1 %is_empty_request, i64 8, i64 %rounded
  %top = load i64, ptr @__ss_top
  %end = add i64 %top, %need
  %limit = load i64, ptr @__ss_limit
  %fits = icmp ule i64 %end, %limit
  br i1 %fits, label %take, label %grow
take:
  store i64 %end, ptr @__ss_top
  %at = inttoptr i64 %top to ptr
  ret ptr %at
grow:
  %grown = call ptr @__ada_ss_extend(i64 %need)
  ret ptr %grown
}

; a mark: current chunk, bump pointer and its limit, restored as they
; were, so a release reads nothing
define linkonce_odr { ptr, i64, i64 } @__ada_sec_stack_mark() nounwind willreturn memory(read) {
entry:
  %chunk = load ptr, ptr @__ss_chunk
  %top = load i64, ptr @__ss_top
  %limit = load i64, ptr @__ss_limit
  %mark0 = insertvalue { ptr, i64, i64 } undef, ptr %chunk, 0
  %mark1 = insertvalue { ptr, i64, i64 } %mark0, i64 %top, 1
  %mark2 = insertvalue { ptr, i64, i64 } %mark1, i64 %limit, 2
  ret { ptr, i64, i64 } %mark2
}

define linkonce_odr void @__ada_sec_stack_release({ ptr, i64, i64 } %mark) nounwind willreturn {
entry:
  %chunk = extractvalue { ptr, i64, i64 } %mark, 0
  %top = extractvalue { ptr, i64, i64 } %mark, 1
  %limit = extractvalue { ptr, i64, i64 } %mark, 2
  store ptr %chunk, ptr @__ss_chunk
  store i64 %top, ptr @__ss_top
  store i64 %limit, ptr @__ss_limit
  ret void
}

define linkonce_odr void @__ada_cpu_relax() alwaysinline nounwind {
  call void asm sideeffect "pause", "~{memory}"()
  ret void
}

; sized for the largest host pthread objects (macOS: mutex 64, cond 48);
; zeroed storage is not a valid mutex or condition everywhere, so main
; initialises them through __ada_tasking_init before elaboration
@__rv_mutex = linkonce_odr global [64 x i8] zeroinitializer, align 8
define linkonce_odr void @__ada_rt_lock() {
entry:
  %rc_fast = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_fast = icmp eq i32 %rc_fast, 0
  br i1 %got_fast, label %out, label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ]
  call void @__ada_cpu_relax()
  %rc_spun = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_spun = icmp eq i32 %rc_spun, 0
  br i1 %got_spun, label %out, label %more
more:
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, 48
  br i1 %keep, label %again, label %block
again:
  br label %spin
block:
  %_l = call i32 @pthread_mutex_lock(ptr @__rv_mutex)
  br label %out
out:
  ret void
}
define linkonce_odr void @__ada_rt_unlock() {
  %_u = call i32 @pthread_mutex_unlock(ptr @__rv_mutex)
  ret void
}
; FUTEX_WAIT_BITSET (9) private (128) on the realtime clock (256),
; so the deadline is the absolute one __ada_rt_now_us reads, and
; FUTEX_WAKE (1) private wakes every bit set
; the one park in the runtime: spin while the word still reads
; %expected, then sleep on it until it changes or the absolute
; deadline passes; the spin is spent once, so a wait
; that has parked goes straight back to sleep on a spurious wake
define linkonce_odr i32 @__ada_wait_word(ptr %w, i32 %expected, ptr %parked, i32 %budget, i64 %deadline) {
entry:
  %ts = alloca [16 x i8], align 8
  br label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ %budget, %leave ]
  %v = load atomic i32, ptr %w acquire, align 4
  %done = icmp ne i32 %v, %expected
  br i1 %done, label %out, label %pause
pause:
  %i2 = add i32 %i, 1
  %more = icmp ult i32 %i2, %budget
  br i1 %more, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %spin
park:
  %now = call i64 @__ada_rt_now_us()
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %past = icmp sge i64 %now, %deadline
  br i1 %past, label %expired, label %arm
arm:
  %_up = atomicrmw add ptr %parked, i32 1 seq_cst
  %recheck = load atomic i32, ptr %w seq_cst, align 4
  %moved = icmp ne i32 %recheck, %expected
  br i1 %moved, label %leave, label %sleep
sleep:
  br i1 %timed, label %clocked, label %wait
clocked:
  %sec = sdiv i64 %deadline, 1000000
  %rem = srem i64 %deadline, 1000000
  %ns = mul i64 %rem, 1000
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  store i64 %sec, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  store i64 %ns, ptr %nsp
  br label %wait
wait:
  %tsp = phi ptr [ %ts, %clocked ], [ null, %sleep ]
  %exp64 = sext i32 %expected to i64
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 393, i64 %exp64, ptr %tsp, ptr null, i64 4294967295)
  br label %leave
leave:
  %_down = atomicrmw sub ptr %parked, i32 1 seq_cst
  br label %spin
out:
  ret i32 0
expired:
  ret i32 1
}

; the fence orders the caller's store of the word before the read of
; the parked count, so no caller has to store it seq_cst itself
define linkonce_odr void @__ada_wake_word(ptr %w, ptr %parked) {
entry:
  fence seq_cst
  %asleep = load atomic i32, ptr %parked seq_cst, align 4
  %any = icmp ne i32 %asleep, 0
  br i1 %any, label %rouse, label %out
rouse:
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 129, i64 2147483647, ptr null)
  br label %out
out:
  ret void
}

; entered with the runtime lock held, which is why it may take the
; task's: that order is the one every path in the runtime keeps
define linkonce_odr void @__ada_release_callers(ptr %tcb) {
entry:
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %qhp = getelementptr i8, ptr %tcb, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %svp = getelementptr i8, ptr %tcb, i64 88  ; Task_Control_Block.SERVED_RENDEZVOUS_LIST
  call void @__ada_task_lock(ptr %tcb)
  br label %qloop
qloop:
  %q = load ptr, ptr %qhp
  %qend = icmp eq ptr %q, null
  br i1 %qend, label %sloop, label %qrel
qrel:
  %qnxp = getelementptr i8, ptr %q, i64 32  ; Rendezvous_Record.NEXT
  %qnx = load ptr, ptr %qnxp
  store atomic ptr %qnx, ptr %qhp monotonic, align 8
  %qep = getelementptr i8, ptr %q, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %qep
  %qcp = getelementptr i8, ptr %q, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %qwp = getelementptr i8, ptr %q, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %qcp seq_cst, align 4
  call void @__ada_wake_word(ptr %qcp, ptr %qwp)
  br label %qloop
sloop:
  %s = load ptr, ptr %svp
  %send = icmp eq ptr %s, null
  br i1 %send, label %done, label %srel
srel:
  %snxp = getelementptr i8, ptr %s, i64 32  ; Rendezvous_Record.NEXT
  %snx = load ptr, ptr %snxp
  store ptr %snx, ptr %svp
  %sep = getelementptr i8, ptr %s, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %sep
  %scp = getelementptr i8, ptr %s, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %swp = getelementptr i8, ptr %s, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %scp seq_cst, align 4
  call void @__ada_wake_word(ptr %scp, ptr %swp)
  br label %sloop
done:
  call void @__ada_task_unlock(ptr %tcb)
  ret void
}

; completion (RM 9.4): the task accepts no more calls, so every caller
; queued or served is released with TASKING_ERROR, and whoever waits
; on this block's word -- an activator, a caller awaiting its
; teardown, a dependent at a terminate alternative -- is told.  Run
; under the runtime lock
define linkonce_odr void @__ada_task_complete(ptr %tcb, i8 %terminated) {
entry:
  %cp = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  store i8 1, ptr %cp
  %dead = icmp ne i8 %terminated, 0
  br i1 %dead, label %mark, label %release
mark:
  %tp = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  store atomic i8 1, ptr %tp release, align 1
  br label %release
release:
  call void @__ada_release_callers(ptr %tcb)
  call void @__ada_task_signal(ptr %tcb)
  ret void
}

; Exception handling runtime
; ---- Raising an exception: a single-phase forced unwind, which runs
;      each protected frame's landing pad and stops at the first that
;      keeps the exception; the stop function reports and terminates
;      when the walk runs out of stack ----
@__ada_unwind_exception = linkonce_odr thread_local(initialexec) global { i64, ptr, [6 x i64] } { i64 4702955620516648019, ptr null, [6 x i64] zeroinitializer }, align 16

define linkonce_odr i32 @__ada_unwind_stop(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context, ptr %argument) nounwind uwtable {
  %at_end_bit = and i32 %actions, 16  ; _UA_END_OF_STACK
  %at_end = icmp ne i32 %at_end_bit, 0
  br i1 %at_end, label %unhandled, label %keep_going
unhandled:
  call void @__ada_report_unhandled()
  unreachable
keep_going:
  ret i32 0  ; _URC_NO_REASON
}

define linkonce_odr void @__ada_report_unhandled() noreturn nounwind cold {
entry:
  %exc_name = load ptr, ptr @__current_exception
  %detail = load ptr, ptr @__reported_detail
  %silent = icmp eq ptr %detail, null
  br i1 %silent, label %report, label %measure
measure:
  %measured = call i64 @strlen(ptr %detail)
  br label %report
report:
  %length = phi i64 [ 0, %entry ], [ %measured, %measure ]
  %format = call ptr @__ada_occurrence_format(ptr %detail, i64 %length)
  %precision = trunc i64 %length to i32
  call i32 (ptr, ...) @printf (ptr %format, ptr @.occurrence.unhandled, ptr %exc_name, i32 %precision, ptr %detail)
  call void @exit (i32 1)
  unreachable
}

define linkonce_odr void @__ada_raise(i64 %exc_id) uwtable noinline cold {
entry:
  %idp = inttoptr i64 %exc_id to ptr
  store ptr %idp, ptr @__current_exception
  %pending = load ptr, ptr @__pending_detail
  store ptr %pending, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  %site_p = call ptr @llvm.returnaddress(i32 0)
  %site = ptrtoint ptr %site_p to i64
  %slot_p = call ptr @llvm.addressofreturnaddress.p0()
  %slot = ptrtoint ptr %slot_p to i64
  %sp0 = add i64 %slot, 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %known, label %unknown
known:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %state = load i64, ptr %state_p
  %is_leap = icmp eq i64 %state, 1
  br i1 %is_leap, label %try_leap, label %settled
settled:
  %is_never = icmp eq i64 %state, 2
  br i1 %is_never, label %go_slow, label %unknown
try_leap:
  %ok = call i64 @__ada_unwind_prepare(ptr %row, i64 %sp0)
  %valid = icmp ne i64 %ok, 0
  br i1 %valid, label %leap, label %unknown
unknown:
  call void @__ada_unwind_record(i64 %site, i64 %sp0)
  br label %go_slow
leap:
  %blk = ptrtoint ptr @__ada_unwind_block to i64
  musttail call void @__ada_unwind_leap(i64 %blk)
  ret void
go_slow:
  %reason = tail call i32 @_Unwind_ForcedUnwind(ptr @__ada_unwind_exception,
      ptr @__ada_unwind_stop, ptr null)
  ret void
}

define linkonce_odr void @__ada_reraise() uwtable noinline cold {
  %exc = call i64 @__ada_current_exception()
  %detail = load ptr, ptr @__reported_detail
  store ptr %detail, ptr @__pending_detail
  tail call void @__ada_raise(i64 %exc)
  ret void
}

; ---- Choosing a frame's landing pad: a per-task direct-mapped cache
;      over the frame tables, so a site is decoded once and not once
;      per raise ----
@__ada_unwind_cache = linkonce_odr thread_local(initialexec) global [128 x { i64, i64 }] zeroinitializer, align 16

define linkonce_odr i32 @__ada_personality(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context) nounwind uwtable {
entry:
  %at_insn = alloca i32, align 4
  %searching = and i32 %actions, 1
  %in_search = icmp ne i32 %searching, 0
  br i1 %in_search, label %onward, label %resolve
resolve:
  store i32 0, ptr %at_insn
  %ip = call i64 @_Unwind_GetIPInfo(ptr %context, ptr %at_insn)
  %before = load i32, ptr %at_insn
  %is_before = icmp ne i32 %before, 0
  %step = select i1 %is_before, i64 0, i64 1
  %site = sub i64 %ip, %step
  %row = lshr i64 %site, 4
  %slot = and i64 %row, 127
  %tagp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 0
  %padp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 1
  %tag = load i64, ptr %tagp
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %remembered, label %decode
remembered:
  %pad = load i64, ptr %padp
  %passes_through = icmp eq i64 %pad, 0
  br i1 %passes_through, label %onward, label %install
install:
  %object = ptrtoint ptr %exception to i64
  call void @_Unwind_SetGR(ptr %context, i32 0, i64 %object)
  call void @_Unwind_SetGR(ptr %context, i32 1, i64 0)
  call void @_Unwind_SetIP(ptr %context, i64 %pad)
  ret i32 7
onward:
  ret i32 8
decode:
  %verdict = call i32 @__gcc_personality_v0(i32 %version, i32 %actions,
      i64 %class, ptr %exception, ptr %context)
  %took_it = icmp eq i32 %verdict, 7
  %passed = icmp eq i32 %verdict, 8
  %answered = or i1 %took_it, %passed
  br i1 %answered, label %remember, label %verbatim
remember:
  %found = call i64 @_Unwind_GetIP(ptr %context)
  %learned = select i1 %took_it, i64 %found, i64 0
  store i64 %learned, ptr %padp
  store i64 %site, ptr %tagp
  ret i32 %verdict
verbatim:
  ret i32 %verdict
}

@__ada_unwind_path = linkonce_odr thread_local(initialexec) global [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }] zeroinitializer, align 16
@__ada_unwind_block = linkonce_odr thread_local(initialexec) global [10 x i64] zeroinitializer, align 16
define linkonce_odr void @__ada_unwind_leap(i64 %blk) naked noinline nounwind {
  call void asm sideeffect "movq (%rdi), %rax\0A\09testb $$1, %al\0A\09je 1f\0A\09movq 8(%rdi), %rbx\0A1:\0A\09testb $$2, %al\0A\09je 2f\0A\09movq 16(%rdi), %rbp\0A2:\0A\09testb $$4, %al\0A\09je 3f\0A\09movq 24(%rdi), %r12\0A3:\0A\09testb $$8, %al\0A\09je 4f\0A\09movq 32(%rdi), %r13\0A4:\0A\09testb $$16, %al\0A\09je 5f\0A\09movq 40(%rdi), %r14\0A5:\0A\09testb $$32, %al\0A\09je 6f\0A\09movq 48(%rdi), %r15\0A6:\0A\09movq 72(%rdi), %rax\0A\09movq 64(%rdi), %rcx\0A\09movq 56(%rdi), %rsp\0A\09xorl %edx, %edx\0A\09jmpq *%rcx", ""()
  unreachable
}
define linkonce_odr i64 @__ada_unwind_prepare(ptr %row, i64 %sp0) nounwind {
entry:
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  %nf = load i64, ptr %nf_p
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  %pad = load i64, ptr %pad_p
  br label %frame
frame:
  %i = phi i64 [ 0, %entry ], [ %i_next, %frame_done ]
  %cfa = phi i64 [ %sp0, %entry ], [ %cfa_next, %frame_done ]
  %mask = phi i64 [ 0, %entry ], [ %mask_next, %frame_done ]
  %done = icmp uge i64 %i, %nf
  br i1 %done, label %commit, label %check
check:
  %ra_want_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  %ra_want = load i64, ptr %ra_want_p
  %k_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 1
  %k = load i64, ptr %k_p
  %cfa_next = add i64 %cfa, %k
  %rao_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa_next, %rao
  %ra_ptr = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr
  %same = icmp eq i64 %ra, %ra_want
  br i1 %same, label %saves, label %fail
saves:
  %m_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 3
  %m = load i64, ptr %m_p
  %mask_next = or i64 %mask, %m
  br label %reg
reg:
  %j = phi i64 [ 0, %saves ], [ %j_next, %reg_next ]
  %j_done = icmp uge i64 %j, 6
  br i1 %j_done, label %frame_done, label %reg_test
reg_test:
  %bit = shl i64 1, %j
  %has = and i64 %m, %bit
  %saved = icmp ne i64 %has, 0
  br i1 %saved, label %reg_load, label %reg_next
reg_load:
  %j4 = add i64 %j, 4
  %o_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %j4
  %o = load i64, ptr %o_p
  %addr = add i64 %cfa_next, %o
  %v_ptr = inttoptr i64 %addr to ptr
  %v = load i64, ptr %v_ptr
  %b_ix = add i64 %j, 1
  %b_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 %b_ix
  store i64 %v, ptr %b_p
  br label %reg_next
reg_next:
  %j_next = add i64 %j, 1
  br label %reg
frame_done:
  %i_next = add i64 %i, 1
  br label %frame
commit:
  store i64 %mask, ptr @__ada_unwind_block
  %sp_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 7
  store i64 %cfa, ptr %sp_p
  %padslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 8
  store i64 %pad, ptr %padslot
  %exc = ptrtoint ptr @__ada_unwind_exception to i64
  %excslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 9
  store i64 %exc, ptr %excslot
  ret i64 1
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_read_uleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  ret i64 %val2
}
define linkonce_odr i64 @__ada_eh_read_sleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  %has_room = icmp ult i64 %shift2, 64
  %sign = and i64 %b64, 64
  %negative = icmp ne i64 %sign, 0
  %do_ext = and i1 %negative, %has_room
  %sh_ext = select i1 %has_room, i64 %shift2, i64 0
  %ones = shl i64 -1, %sh_ext
  %extended = or i64 %val2, %ones
  %res = select i1 %do_ext, i64 %extended, i64 %val2
  ret i64 %res
}
define linkonce_odr i64 @__ada_eh_read_pointer(ptr %cur, i64 %enc) nounwind {
entry:
  %p = load ptr, ptr %cur
  %p_i = ptrtoint ptr %p to i64
  %low = and i64 %enc, 15
  %app = and i64 %enc, 112
  %abs = icmp eq i64 %app, 0
  %pcrel = icmp eq i64 %app, 16
  %app_ok = or i1 %abs, %pcrel
  br i1 %app_ok, label %size, label %fail
size:
  switch i64 %low, label %fail [
    i64 0, label %d8
    i64 4, label %d8
    i64 12, label %d8
    i64 3, label %d4u
    i64 11, label %d4s
  ]
d4u:
  %vu32 = load i32, ptr %p, align 1
  %vu = zext i32 %vu32 to i64
  br label %join
d4s:
  %vs32 = load i32, ptr %p, align 1
  %vs = sext i32 %vs32 to i64
  br label %join
d8:
  %v64 = load i64, ptr %p, align 1
  br label %join
join:
  %val = phi i64 [ %vu, %d4u ], [ %vs, %d4s ], [ %v64, %d8 ]
  %adv = phi i64 [ 4, %d4u ], [ 4, %d4s ], [ 8, %d8 ]
  %pn = getelementptr i8, ptr %p, i64 %adv
  store ptr %pn, ptr %cur
  %base = select i1 %pcrel, i64 %p_i, i64 0
  %raw = add i64 %base, %val
  %null_raw = icmp eq i64 %raw, 0
  br i1 %null_raw, label %fail, label %maybe_ind
maybe_ind:
  %indbit = and i64 %enc, 128
  %ind = icmp ne i64 %indbit, 0
  br i1 %ind, label %deref, label %direct
deref:
  %slot_ptr = inttoptr i64 %raw to ptr
  %final = load i64, ptr %slot_ptr, align 8
  ret i64 %final
direct:
  ret i64 %raw
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_reg_slot(i64 %reg) nounwind {
entry:
  switch i64 %reg, label %none [
    i64 3, label %s0
    i64 6, label %s1
    i64 12, label %s2
    i64 13, label %s3
    i64 14, label %s4
    i64 15, label %s5
    i64 16, label %s6
  ]
s0:
  ret i64 0
s1:
  ret i64 1
s2:
  ret i64 2
s3:
  ret i64 3
s4:
  ret i64 4
s5:
  ret i64 5
s6:
  ret i64 6
none:
  ret i64 -1
}
define linkonce_odr i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta) nounwind {
entry:
  %cur = alloca ptr, align 8
  %len32 = load i32, ptr %cie, align 1
  %huge = icmp eq i32 %len32, -1
  br i1 %huge, label %fail, label %len_ok
len_ok:
  %len = zext i32 %len32 to i64
  %cie_i = ptrtoint ptr %cie to i64
  %body_i = add i64 %cie_i, 4
  %end_i = add i64 %body_i, %len
  %id_p = getelementptr i8, ptr %cie, i64 4
  %id = load i32, ptr %id_p, align 1
  %is_cie = icmp eq i32 %id, 0
  br i1 %is_cie, label %id_ok, label %fail
id_ok:
  %v_p = getelementptr i8, ptr %cie, i64 8
  %v = load i8, ptr %v_p, align 1
  %v1 = icmp eq i8 %v, 1
  %v3 = icmp eq i8 %v, 3
  %v_ok = or i1 %v1, %v3
  br i1 %v_ok, label %find_nul, label %fail
find_nul:
  %aug0 = getelementptr i8, ptr %cie, i64 9
  br label %nul
nul:
  %np = phi ptr [ %aug0, %find_nul ], [ %npn, %nul_more ]
  %c = load i8, ptr %np, align 1
  %endstr = icmp eq i8 %c, 0
  br i1 %endstr, label %fields, label %nul_more
nul_more:
  %npn = getelementptr i8, ptr %np, i64 1
  br label %nul
fields:
  %after_nul = getelementptr i8, ptr %np, i64 1
  store ptr %after_nul, ptr %cur
  %code = call i64 @__ada_eh_read_uleb(ptr %cur)
  %data = call i64 @__ada_eh_read_sleb(ptr %cur)
  %ra = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ra_ok = icmp eq i64 %ra, 16
  br i1 %ra_ok, label %defaults, label %fail
defaults:
  %m0 = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  store i64 %code, ptr %m0
  %m1 = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  store i64 %data, ptr %m1
  %m2 = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  store i64 0, ptr %m2
  %m3 = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  store i64 0, ptr %m3
  %m5 = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  store i64 %end_i, ptr %m5
  %m6 = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  store i64 0, ptr %m6
  %a0 = load i8, ptr %aug0, align 1
  %noaug = icmp eq i8 %a0, 0
  br i1 %noaug, label %plain, label %need_z
plain:
  %ip = load ptr, ptr %cur
  %ip_i = ptrtoint ptr %ip to i64
  %m4a = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %ip_i, ptr %m4a
  ret i64 0
need_z:
  %isz = icmp eq i8 %a0, 122
  br i1 %isz, label %zed, label %fail
zed:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %adp = load ptr, ptr %cur
  %adp_i = ptrtoint ptr %adp to i64
  %instr_i = add i64 %adp_i, %alen
  %m4b = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %instr_i, ptr %m4b
  store i64 1, ptr %m6
  %aug1 = getelementptr i8, ptr %aug0, i64 1
  br label %ach
ach:
  %ap = phi ptr [ %aug1, %zed ], [ %apn, %ach_next ]
  %ac = load i8, ptr %ap, align 1
  switch i8 %ac, label %fail [
    i8 0, label %done
    i8 80, label %pers
    i8 76, label %lsda
    i8 82, label %renc
  ]
pers:
  %pe_p = load ptr, ptr %cur
  %pe = load i8, ptr %pe_p, align 1
  %pe_n = getelementptr i8, ptr %pe_p, i64 1
  store ptr %pe_n, ptr %cur
  %pe64 = zext i8 %pe to i64
  %pv = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %pe64)
  %pv0 = icmp eq i64 %pv, 0
  br i1 %pv0, label %fail, label %pers_ok
pers_ok:
  store i64 %pv, ptr %m2
  br label %ach_next
lsda:
  %lp = load ptr, ptr %cur
  %lp_n = getelementptr i8, ptr %lp, i64 1
  store ptr %lp_n, ptr %cur
  br label %ach_next
renc:
  %rp = load ptr, ptr %cur
  %re = load i8, ptr %rp, align 1
  %rp_n = getelementptr i8, ptr %rp, i64 1
  store ptr %rp_n, ptr %cur
  %re64 = zext i8 %re to i64
  store i64 %re64, ptr %m3
  br label %ach_next
ach_next:
  %apn = getelementptr i8, ptr %ap, i64 1
  br label %ach
done:
  ret i64 0
fail:
  ret i64 1
}
define linkonce_odr i64 @__ada_eh_frame_rules(i64 %pc_begin, i64 %target, ptr %ci_start, ptr %ci_end, ptr %fi_start, ptr %fi_end, i64 %code_align, i64 %data_align, i64 %lax, ptr %out) nounwind {
entry:
  %cur = alloca ptr, align 8
  %loc = alloca i64, align 8
  %cfa_reg = alloca i64, align 8
  %cfa_off = alloca i64, align 8
  %mask = alloca i64, align 8
  %offs = alloca [7 x i64], align 8
  %cie_mask = alloca i64, align 8
  %cie_offs = alloca [7 x i64], align 8
  %rs_creg = alloca [4 x i64], align 8
  %rs_coff = alloca [4 x i64], align 8
  %rs_mask = alloca [4 x i64], align 8
  %rs_offs = alloca [28 x i64], align 8
  %rs_top = alloca i64, align 8
  %phase = alloca i64, align 8
  %strict = icmp eq i64 %lax, 0
  store ptr %ci_start, ptr %cur
  store i64 %pc_begin, ptr %loc
  store i64 0, ptr %cfa_reg
  store i64 0, ptr %cfa_off
  store i64 0, ptr %mask
  store i64 0, ptr %cie_mask
  store i64 0, ptr %rs_top
  store i64 0, ptr %phase
  br label %step
step:
  %p = load ptr, ptr %cur
  %ph = load i64, ptr %phase
  %in_cie = icmp eq i64 %ph, 0
  %pend = select i1 %in_cie, ptr %ci_end, ptr %fi_end
  %p_i = ptrtoint ptr %p to i64
  %e_i = ptrtoint ptr %pend to i64
  %more = icmp ult i64 %p_i, %e_i
  br i1 %more, label %fetch, label %phase_end
phase_end:
  br i1 %in_cie, label %to_fde, label %finish
to_fde:
  %m0 = load i64, ptr %mask
  store i64 %m0, ptr %cie_mask
  br label %snap
snap:
  %si = phi i64 [ 0, %to_fde ], [ %si_n, %snap ]
  %s_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %si
  %s_v = load i64, ptr %s_src
  %s_dst = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %si
  store i64 %s_v, ptr %s_dst
  %si_n = add i64 %si, 1
  %s_done = icmp uge i64 %si_n, 7
  br i1 %s_done, label %snapped, label %snap
snapped:
  store ptr %fi_start, ptr %cur
  store i64 1, ptr %phase
  br label %step
fetch:
  %op8 = load i8, ptr %p, align 1
  %p1 = getelementptr i8, ptr %p, i64 1
  store ptr %p1, ptr %cur
  %op = zext i8 %op8 to i64
  %hi = lshr i64 %op, 6
  switch i64 %hi, label %ext [
    i64 1, label %adv_small
    i64 2, label %off_small
    i64 3, label %restore_op
  ]
adv_small:
  %d_s = and i64 %op, 63
  br label %advance
adv1:
  %pa1 = load ptr, ptr %cur
  %b1 = load i8, ptr %pa1, align 1
  %pa1n = getelementptr i8, ptr %pa1, i64 1
  store ptr %pa1n, ptr %cur
  %d1 = zext i8 %b1 to i64
  br label %advance
adv2:
  %pa2 = load ptr, ptr %cur
  %b2 = load i16, ptr %pa2, align 1
  %pa2n = getelementptr i8, ptr %pa2, i64 2
  store ptr %pa2n, ptr %cur
  %d2 = zext i16 %b2 to i64
  br label %advance
adv4:
  %pa4 = load ptr, ptr %cur
  %b4 = load i32, ptr %pa4, align 1
  %pa4n = getelementptr i8, ptr %pa4, i64 4
  store ptr %pa4n, ptr %cur
  %d4 = zext i32 %b4 to i64
  br label %advance
advance:
  %adelta = phi i64 [ %d_s, %adv_small ], [ %d1, %adv1 ], [ %d2, %adv2 ], [ %d4, %adv4 ]
  %scaled = mul i64 %adelta, %code_align
  %l0 = load i64, ptr %loc
  %l1 = add i64 %l0, %scaled
  store i64 %l1, ptr %loc
  %past = icmp ugt i64 %l1, %target
  %stop = and i1 %past, %strict
  br i1 %stop, label %finish, label %step
off_small:
  %r_s = and i64 %op, 63
  %n_s = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_s = mul i64 %n_s, %data_align
  br label %setrule
off_ext:
  %r_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_e = mul i64 %n_e, %data_align
  br label %setrule
off_sf:
  %r_f = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_f = call i64 @__ada_eh_read_sleb(ptr %cur)
  %o_f = mul i64 %n_f, %data_align
  br label %setrule
setrule:
  %sreg = phi i64 [ %r_s, %off_small ], [ %r_e, %off_ext ], [ %r_f, %off_sf ]
  %soff = phi i64 [ %o_s, %off_small ], [ %o_e, %off_ext ], [ %o_f, %off_sf ]
  %slot = call i64 @__ada_eh_reg_slot(i64 %sreg)
  %untracked = icmp slt i64 %slot, 0
  br i1 %untracked, label %step, label %set2
set2:
  %m1 = load i64, ptr %mask
  %bit = shl i64 1, %slot
  %m2 = or i64 %m1, %bit
  store i64 %m2, ptr %mask
  %o_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot
  store i64 %soff, ptr %o_p
  br label %step
restore_op:
  %r_r = and i64 %op, 63
  br label %dorestore
restore_ext:
  %r_x = call i64 @__ada_eh_read_uleb(ptr %cur)
  br label %dorestore
dorestore:
  %rreg = phi i64 [ %r_r, %restore_op ], [ %r_x, %restore_ext ]
  %ph_r = load i64, ptr %phase
  %in_cie_r = icmp eq i64 %ph_r, 0
  br i1 %in_cie_r, label %refuse, label %dorestore2
dorestore2:
  %slot_r = call i64 @__ada_eh_reg_slot(i64 %rreg)
  %untracked_r = icmp slt i64 %slot_r, 0
  br i1 %untracked_r, label %step, label %dorestore3
dorestore3:
  %cm = load i64, ptr %cie_mask
  %cbit = shl i64 1, %slot_r
  %chas = and i64 %cm, %cbit
  %m3 = load i64, ptr %mask
  %cinv = xor i64 %cbit, -1
  %m3c = and i64 %m3, %cinv
  %m4 = or i64 %m3c, %chas
  store i64 %m4, ptr %mask
  %co_p = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %slot_r
  %cov = load i64, ptr %co_p
  %o_p2 = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot_r
  store i64 %cov, ptr %o_p2
  br label %step
ext:
  switch i64 %op, label %refuse [
    i64 0, label %step
    i64 2, label %adv1
    i64 3, label %adv2
    i64 4, label %adv4
    i64 5, label %off_ext
    i64 6, label %restore_ext
    i64 7, label %undef_op
    i64 8, label %sameval
    i64 9, label %reg_op
    i64 10, label %remember
    i64 11, label %recall
    i64 12, label %def_cfa
    i64 13, label %def_cfa_reg
    i64 14, label %def_cfa_off
    i64 15, label %cfa_expr
    i64 16, label %expr_op
    i64 17, label %off_sf
    i64 18, label %def_cfa_sf
    i64 19, label %def_cfa_off_sf
    i64 20, label %val_off
    i64 21, label %val_off_sf
    i64 22, label %val_expr
    i64 46, label %args_size
  ]
undef_op:
  %r_u = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_u = call i64 @__ada_eh_reg_slot(i64 %r_u)
  %tracked_u = icmp sge i64 %slot_u, 0
  br i1 %tracked_u, label %refuse, label %step
sameval:
  %r_v = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_v = call i64 @__ada_eh_reg_slot(i64 %r_v)
  %untracked_v = icmp slt i64 %slot_v, 0
  br i1 %untracked_v, label %step, label %sameval2
sameval2:
  %is_ra = icmp eq i64 %slot_v, 6
  br i1 %is_ra, label %refuse, label %sameval3
sameval3:
  %vbit = shl i64 1, %slot_v
  %vinv = xor i64 %vbit, -1
  %m5 = load i64, ptr %mask
  %m6 = and i64 %m5, %vinv
  store i64 %m6, ptr %mask
  br label %step
reg_op:
  %r_a = call i64 @__ada_eh_read_uleb(ptr %cur)
  %r_b = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_a = call i64 @__ada_eh_reg_slot(i64 %r_a)
  %tracked_a = icmp sge i64 %slot_a, 0
  br i1 %tracked_a, label %refuse, label %step
remember:
  %t = load i64, ptr %rs_top
  %full = icmp uge i64 %t, 4
  br i1 %full, label %refuse, label %push
push:
  %cr_now = load i64, ptr %cfa_reg
  %rc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t
  store i64 %cr_now, ptr %rc_p
  %co_now = load i64, ptr %cfa_off
  %ro_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t
  store i64 %co_now, ptr %ro_p
  %m_now = load i64, ptr %mask
  %rm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t
  store i64 %m_now, ptr %rm_p
  %t7 = mul i64 %t, 7
  br label %push_reg
push_reg:
  %pi = phi i64 [ 0, %push ], [ %pi_n, %push_reg ]
  %ps = getelementptr [7 x i64], ptr %offs, i64 0, i64 %pi
  %pv2 = load i64, ptr %ps
  %pdx = add i64 %t7, %pi
  %pd = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %pdx
  store i64 %pv2, ptr %pd
  %pi_n = add i64 %pi, 1
  %p_done = icmp uge i64 %pi_n, 7
  br i1 %p_done, label %pushed, label %push_reg
pushed:
  %t1 = add i64 %t, 1
  store i64 %t1, ptr %rs_top
  br label %step
recall:
  %t2 = load i64, ptr %rs_top
  %none = icmp eq i64 %t2, 0
  br i1 %none, label %refuse, label %pop
pop:
  %t3 = sub i64 %t2, 1
  store i64 %t3, ptr %rs_top
  %qc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t3
  %qc = load i64, ptr %qc_p
  store i64 %qc, ptr %cfa_reg
  %qo_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t3
  %qo = load i64, ptr %qo_p
  store i64 %qo, ptr %cfa_off
  %qm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t3
  %qm = load i64, ptr %qm_p
  store i64 %qm, ptr %mask
  %t37 = mul i64 %t3, 7
  br label %pop_reg
pop_reg:
  %qi = phi i64 [ 0, %pop ], [ %qi_n, %pop_reg ]
  %qdx = add i64 %t37, %qi
  %qs = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %qdx
  %qv = load i64, ptr %qs
  %qd = getelementptr [7 x i64], ptr %offs, i64 0, i64 %qi
  store i64 %qv, ptr %qd
  %qi_n = add i64 %qi, 1
  %q_done = icmp uge i64 %qi_n, 7
  br i1 %q_done, label %step, label %pop_reg
def_cfa:
  %cr = call i64 @__ada_eh_read_uleb(ptr %cur)
  %co = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr, ptr %cfa_reg
  store i64 %co, ptr %cfa_off
  br label %step
def_cfa_reg:
  %cr2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr2, ptr %cfa_reg
  br label %step
def_cfa_off:
  %co2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %co2, ptr %cfa_off
  br label %step
cfa_expr:
  %el = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep = load ptr, ptr %cur
  %ep_n = getelementptr i8, ptr %ep, i64 %el
  store ptr %ep_n, ptr %cur
  br i1 %strict, label %refuse, label %step
expr_op:
  %er = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep2 = load ptr, ptr %cur
  %ep2_n = getelementptr i8, ptr %ep2, i64 %el2
  store ptr %ep2_n, ptr %cur
  %slot_e = call i64 @__ada_eh_reg_slot(i64 %er)
  %tracked_e = icmp sge i64 %slot_e, 0
  %bad_e = and i1 %tracked_e, %strict
  br i1 %bad_e, label %refuse, label %step
def_cfa_sf:
  %cr3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n3 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co3 = mul i64 %n3, %data_align
  store i64 %cr3, ptr %cfa_reg
  store i64 %co3, ptr %cfa_off
  br label %step
def_cfa_off_sf:
  %n4 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co4 = mul i64 %n4, %data_align
  store i64 %co4, ptr %cfa_off
  br label %step
val_off:
  %rv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_w = call i64 @__ada_eh_reg_slot(i64 %rv)
  %tracked_w = icmp sge i64 %slot_w, 0
  %bad_w = and i1 %tracked_w, %strict
  br i1 %bad_w, label %refuse, label %step
val_off_sf:
  %rv2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv2 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %slot_x = call i64 @__ada_eh_reg_slot(i64 %rv2)
  %tracked_x = icmp sge i64 %slot_x, 0
  %bad_x = and i1 %tracked_x, %strict
  br i1 %bad_x, label %refuse, label %step
val_expr:
  %rv3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep3 = load ptr, ptr %cur
  %ep3_n = getelementptr i8, ptr %ep3, i64 %el3
  store ptr %ep3_n, ptr %cur
  %slot_y = call i64 @__ada_eh_reg_slot(i64 %rv3)
  %tracked_y = icmp sge i64 %slot_y, 0
  %bad_y = and i1 %tracked_y, %strict
  br i1 %bad_y, label %refuse, label %step
args_size:
  %asz = call i64 @__ada_eh_read_uleb(ptr %cur)
  %asz_bad = icmp ne i64 %asz, 0
  br i1 %asz_bad, label %refuse, label %step
finish:
  br i1 %strict, label %strict_out, label %lax_out
lax_out:
  ret i64 0
strict_out:
  %fcr = load i64, ptr %cfa_reg
  %on_rsp = icmp eq i64 %fcr, 7
  br i1 %on_rsp, label %chk_off, label %refuse
chk_off:
  %fco = load i64, ptr %cfa_off
  %zero_off = icmp eq i64 %fco, 0
  br i1 %zero_off, label %refuse, label %chk_align
chk_align:
  %misal = and i64 %fco, 7
  %misaligned = icmp ne i64 %misal, 0
  br i1 %misaligned, label %refuse, label %chk_size
chk_size:
  %toobig = icmp ugt i64 %fco, 1048576
  br i1 %toobig, label %refuse, label %chk_ra
chk_ra:
  %fm = load i64, ptr %mask
  %ra_rule = and i64 %fm, 64
  %no_ra = icmp eq i64 %ra_rule, 0
  br i1 %no_ra, label %refuse, label %emit_out
emit_out:
  %o1 = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  store i64 %fco, ptr %o1
  %ra_off_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 6
  %ra_off = load i64, ptr %ra_off_p
  %o2 = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  store i64 %ra_off, ptr %o2
  %saves_only = and i64 %fm, 63
  %o3 = getelementptr [10 x i64], ptr %out, i64 0, i64 3
  store i64 %saves_only, ptr %o3
  br label %emit_offs
emit_offs:
  %ei = phi i64 [ 0, %emit_out ], [ %ei_n, %emit_offs ]
  %e_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %ei
  %e_v = load i64, ptr %e_src
  %ei4 = add i64 %ei, 4
  %e_dst = getelementptr [10 x i64], ptr %out, i64 0, i64 %ei4
  store i64 %e_v, ptr %e_dst
  %ei_n = add i64 %ei, 1
  %e_done = icmp uge i64 %ei_n, 6
  br i1 %e_done, label %emitted, label %emit_offs
emitted:
  ret i64 0
refuse:
  ret i64 1
}
define linkonce_odr void @__ada_unwind_record(i64 %site, i64 %sp0) nounwind {
entry:
  %bases = alloca [3 x i64], align 8
  %meta = alloca [8 x i64], align 8
  %out = alloca [10 x i64], align 8
  %cur = alloca ptr, align 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %vacant = icmp eq i64 %tag, 0
  %ours = icmp eq i64 %tag, %site
  %claimable = or i1 %vacant, %ours
  br i1 %claimable, label %check_settled, label %out_ret
check_settled:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %st0 = load i64, ptr %state_p
  %is_never = icmp eq i64 %st0, 2
  %settled = and i1 %ours, %is_never
  br i1 %settled, label %out_ret, label %check_tired
check_tired:
  %recs_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 3
  %recs = load i64, ptr %recs_p
  %tired = icmp uge i64 %recs, 16
  br i1 %tired, label %mark_never, label %claim
claim:
  store i64 %site, ptr %row
  store i64 0, ptr %state_p
  %recs1 = add i64 %recs, 1
  store i64 %recs1, ptr %recs_p
  br label %walk
walk:
  %pc = phi i64 [ %site, %claim ], [ %ra, %stepped ]
  %sp = phi i64 [ %sp0, %claim ], [ %cfa, %stepped ]
  %i = phi i64 [ 0, %claim ], [ %i1, %stepped ]
  %deep = icmp uge i64 %i, 8
  br i1 %deep, label %mark_never, label %find
find:
  %pcm1 = sub i64 %pc, 1
  %pc_ptr = inttoptr i64 %pcm1 to ptr
  %fde = call ptr @_Unwind_Find_FDE(ptr %pc_ptr, ptr %bases)
  %nofde = icmp eq ptr %fde, null
  br i1 %nofde, label %mark_never, label %fde_head
fde_head:
  %flen32 = load i32, ptr %fde, align 1
  %fhuge = icmp eq i32 %flen32, -1
  br i1 %fhuge, label %mark_never, label %fde_head2
fde_head2:
  %flen = zext i32 %flen32 to i64
  %fde_i = ptrtoint ptr %fde to i64
  %fbody = add i64 %fde_i, 4
  %fend_i = add i64 %fbody, %flen
  %dp = getelementptr i8, ptr %fde, i64 4
  %delta32 = load i32, ptr %dp, align 1
  %isc = icmp eq i32 %delta32, 0
  br i1 %isc, label %mark_never, label %fde_head3
fde_head3:
  %delta = zext i32 %delta32 to i64
  %cie_i = sub i64 %fbody, %delta
  %cie = inttoptr i64 %cie_i to ptr
  %cst = call i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta)
  %cbad = icmp ne i64 %cst, 0
  br i1 %cbad, label %mark_never, label %fde_fields
fde_fields:
  %pcb_p = getelementptr i8, ptr %fde, i64 8
  store ptr %pcb_p, ptr %cur
  %enc_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  %fenc = load i64, ptr %enc_p
  %pcb = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %fenc)
  %pcb0 = icmp eq i64 %pcb, 0
  br i1 %pcb0, label %mark_never, label %fde_range
fde_range:
  %low = and i64 %fenc, 15
  switch i64 %low, label %mark_never [
    i64 0, label %r8
    i64 4, label %r8
    i64 12, label %r8
    i64 3, label %r4
    i64 11, label %r4
  ]
r4:
  %rp4 = load ptr, ptr %cur
  %rv4 = load i32, ptr %rp4, align 1
  %range4 = zext i32 %rv4 to i64
  %rp4n = getelementptr i8, ptr %rp4, i64 4
  store ptr %rp4n, ptr %cur
  br label %ranged
r8:
  %rp8 = load ptr, ptr %cur
  %range8 = load i64, ptr %rp8, align 1
  %rp8n = getelementptr i8, ptr %rp8, i64 8
  store ptr %rp8n, ptr %cur
  br label %ranged
ranged:
  %range = phi i64 [ %range4, %r4 ], [ %range8, %r8 ]
  %hz_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  %hz = load i64, ptr %hz_p
  %skipaug = icmp ne i64 %hz, 0
  br i1 %skipaug, label %fde_aug, label %fde_instr
fde_aug:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ap0 = load ptr, ptr %cur
  %ap1 = getelementptr i8, ptr %ap0, i64 %alen
  store ptr %ap1, ptr %cur
  br label %fde_instr
fde_instr:
  %fi = load ptr, ptr %cur
  %fe = inttoptr i64 %fend_i to ptr
  %ci_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  %ci_i = load i64, ptr %ci_p
  %ci = inttoptr i64 %ci_i to ptr
  %ce_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  %ce_i = load i64, ptr %ce_p
  %ce = inttoptr i64 %ce_i to ptr
  %ca_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  %ca = load i64, ptr %ca_p
  %da_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  %da = load i64, ptr %da_p
  %rel = sub i64 %pcm1, %pcb
  %inside = icmp ult i64 %rel, %range
  br i1 %inside, label %pers_gate, label %mark_never
pers_gate:
  %pp = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  %pers = load i64, ptr %pp
  %plain = icmp eq i64 %pers, 0
  br i1 %plain, label %step_frame, label %pers_check
pers_check:
  %ours_pers = ptrtoint ptr @__ada_personality to i64
  %match = icmp eq i64 %pers, %ours_pers
  br i1 %match, label %pad_probe, label %mark_never
pad_probe:
  %key = sub i64 %pc, 1
  %kh = lshr i64 %key, 4
  %kidx = and i64 %kh, 127
  %lrow = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %kidx
  %ltag = load i64, ptr %lrow
  %lknown = icmp eq i64 %ltag, %key
  br i1 %lknown, label %pad_read, label %out_ret
pad_read:
  %lpad_p = getelementptr { i64, i64 }, ptr %lrow, i64 0, i32 1
  %lpad = load i64, ptr %lpad_p
  %passes = icmp eq i64 %lpad, 0
  br i1 %passes, label %step_frame, label %handler
handler:
  %hs = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 0, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 1, ptr %out)
  %hbad = icmp ne i64 %hs, 0
  br i1 %hbad, label %mark_never, label %learned
learned:
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  store i64 %lpad, ptr %pad_p
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  store i64 %i, ptr %nf_p
  store i64 1, ptr %state_p
  br label %out_ret
step_frame:
  %ss = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 %pcm1, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 0, ptr %out)
  %sbad = icmp ne i64 %ss, 0
  br i1 %sbad, label %mark_never, label %geom
geom:
  %k_p = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  %k = load i64, ptr %k_p
  %kz = icmp eq i64 %k, 0
  br i1 %kz, label %mark_never, label %geom2
geom2:
  %kmis = and i64 %k, 7
  %kbad = icmp ne i64 %kmis, 0
  br i1 %kbad, label %mark_never, label %geom3
geom3:
  %ktoobig = icmp ugt i64 %k, 1048576
  br i1 %ktoobig, label %mark_never, label %geom4
geom4:
  %cfa = add i64 %sp, %k
  %rao_p = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa, %rao
  %ra_ptr2 = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr2
  %ra0 = icmp eq i64 %ra, 0
  br i1 %ra0, label %mark_never, label %save_rec
save_rec:
  %rec0 = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  store i64 %ra, ptr %rec0
  br label %copy
copy:
  %cx = phi i64 [ 1, %save_rec ], [ %cx_n, %copy_body ]
  %cdone = icmp ugt i64 %cx, 9
  br i1 %cdone, label %stepped, label %copy_body
copy_body:
  %src = getelementptr [10 x i64], ptr %out, i64 0, i64 %cx
  %sv = load i64, ptr %src
  %dst = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %cx
  store i64 %sv, ptr %dst
  %cx_n = add i64 %cx, 1
  br label %copy
stepped:
  %i1 = add i64 %i, 1
  br label %walk
mark_never:
  store i64 %site, ptr %row
  store i64 2, ptr %state_p
  br label %out_ret
out_ret:
  ret void
}
define linkonce_odr i64 @__ada_current_exception() nounwind willreturn {
  %idp = load ptr, ptr @__current_exception
  %exc = ptrtoint ptr %idp to i64
  ret i64 %exc
}

@.occurrence.bare = linkonce_odr constant [6 x i8] c"%s%s\0A\00", align 2
@.occurrence.inline = linkonce_odr constant [13 x i8] c"%s%s : %.*s\0A\00", align 2
@.occurrence.block = linkonce_odr constant [10 x i8] c"%s%s\0A%.*s\00", align 2
@.occurrence.unhandled = linkonce_odr constant [22 x i8] c"Unhandled exception: \00", align 2
define linkonce_odr ptr @__ada_occurrence_format(ptr %text, i64 %length) nounwind {
entry:
  %bare = icmp slt i64 %length, 1
  br i1 %bare, label %named, label %shaped
named:
  ret ptr @.occurrence.bare
shaped:
  %last_at = sub i64 %length, 1
  %last_p = getelementptr i8, ptr %text, i64 %last_at
  %last = load i8, ptr %last_p
  %block = icmp eq i8 %last, 10
  %format = select i1 %block, ptr @.occurrence.block, ptr @.occurrence.inline
  ret ptr %format
}

define linkonce_odr void @__ada_task_signal(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %_bump = atomicrmw add ptr %wp, i32 1 seq_cst
  call void @__ada_wake_word(ptr %wp, ptr %pp)
  ret void
}

; ---- One mutual-exclusion word, 0 free and -1 held, over a parked
;      count beside it: a task's entry queue and a protected object
;      each keep one in their own storage, and each takes it through
;      here.  A thread that holds one never asks for the runtime
;      lock: the order is always runtime lock first, own lock second
define linkonce_odr void @__ada_lock_word(ptr %lw, ptr %lp) {
entry:
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %got = cmpxchg ptr %lw, i32 0, i32 -1 acquire monotonic
  %ok = extractvalue { i32, i1 } %got, 1
  br i1 %ok, label %out, label %busy
busy:
  %fresh = icmp slt i32 %b, 0
  br i1 %fresh, label %ask, label %have
ask:
  %asked = call i32 @__ada_spin_budget()
  br label %have
have:
  %budget = phi i32 [ %asked, %ask ], [ %b, %busy ]
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, %budget
  br i1 %keep, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %try
park:
  %held = extractvalue { i32, i1 } %got, 0
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 %held, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_unlock_word(ptr %lw, ptr %lp) {
  store atomic i32 0, ptr %lw release, align 4
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_lock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_unlock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; ---- What a spin is worth right now: one unit of budget per online
;      core, never more than the cap, nothing at all on a uniprocessor
;      where the holder cannot be running beside us, and only a token
;      when the task threads already outnumber the cores
define linkonce_odr i32 @__ada_spin_budget() nounwind willreturn {
entry:
  %cores = load atomic i32, ptr @__ada_spin_cores monotonic, align 4
  %unknown = icmp slt i32 %cores, 1
  br i1 %unknown, label %flat, label %known
flat:
  ret i32 16384
known:
  %alone = icmp eq i32 %cores, 1
  br i1 %alone, label %cold, label %share
share:
  %threads = load atomic i32, ptr @__ada_task_threads monotonic, align 4
  %runnable = add i32 %threads, 1
  %crowded = icmp sgt i32 %runnable, %cores
  br i1 %crowded, label %token, label %room
token:
  ret i32 64
room:
  %wide = icmp sgt i32 %cores, 8
  %spread = select i1 %wide, i32 8, i32 %cores
  %budget = mul i32 %spread, 2048
  ret i32 %budget
cold:
  ret i32 0
}

define linkonce_odr void @__ada_master_disown(ptr %rec) {
entry:
  %op = getelementptr i8, ptr %rec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %walk
walk:
  %oh = getelementptr i8, ptr %owner, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  br label %loop
loop:
  %slot = phi ptr [ %oh, %walk ], [ %np, %step ]
  %node = load ptr, ptr %slot
  %end = icmp eq ptr %node, null
  br i1 %end, label %done, label %chk
chk:
  %hit = icmp eq ptr %node, %rec
  br i1 %hit, label %unlink, label %step
unlink:
  %np2 = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  %next = load ptr, ptr %np2
  store ptr %next, ptr %slot
  br label %done
step:
  %np = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  br label %loop
done:
  ret void
}

define linkonce_odr void @__ada_all_tasks_unlink(ptr %tcb) {
entry:
  %nxp = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  br label %restart
restart:
  %head = load atomic ptr, ptr @__all_tasks acquire, align 8
  %ishead = icmp eq ptr %head, %tcb
  br i1 %ishead, label %pophead, label %walkstart
pophead:
  %nx = load ptr, ptr %nxp
  %swap = cmpxchg ptr @__all_tasks, ptr %tcb, ptr %nx acq_rel monotonic
  %won = extractvalue { ptr, i1 } %swap, 1
  br i1 %won, label %out, label %restart  ; a push made this interior
walkstart:
  %none = icmp eq ptr %head, null
  br i1 %none, label %out, label %walk
walk:
  %prev = phi ptr [ %head, %walkstart ], [ %cur, %step ]
  %pnp = getelementptr i8, ptr %prev, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %cur = load ptr, ptr %pnp
  %atend = icmp eq ptr %cur, null
  br i1 %atend, label %out, label %chk
chk:
  %hit = icmp eq ptr %cur, %tcb
  br i1 %hit, label %unlink, label %step
step:
  br label %walk
unlink:
  %nx2 = load ptr, ptr %nxp
  store ptr %nx2, ptr %pnp
  br label %out
out:
  ret void
}

define linkonce_odr void @__ada_master_release(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  call void @__ada_master_disown(ptr %rec)
  %headp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  %rp = getelementptr i8, ptr %rec, i64 49  ; Master_Record.RECLAIM_DEPENDENTS
  %rd = load i8, ptr %rp
  %reclaim = icmp ne i8 %rd, 0
  br i1 %reclaim, label %uloop, label %keep
keep:
  call void @__ada_rt_unlock()
  br label %pop
uloop:
  %ut = phi ptr [ %head, %entry ], [ %unext, %ubody ]
  %uend = icmp eq ptr %ut, null
  br i1 %uend, label %unlocked, label %ubody
ubody:
  call void @__ada_all_tasks_unlink(ptr %ut)
  %unp = getelementptr i8, ptr %ut, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %unext = load ptr, ptr %unp
  br label %uloop
unlocked:
  call void @__ada_rt_unlock()
  br label %floop
floop:
  %ft = phi ptr [ %head, %unlocked ], [ %fnext, %fbody ]
  %fend = icmp eq ptr %ft, null
  br i1 %fend, label %pop, label %fbody
fbody:
  %fnp = getelementptr i8, ptr %ft, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %fnext = load ptr, ptr %fnp
  %fdp = getelementptr i8, ptr %ft, i64 144  ; Task_Control_Block.DISCRIMINANT_BLOCK
  %fdb = load ptr, ptr %fdp
  call void @free(ptr %fdb)
  %fal = getelementptr i8, ptr %ft, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %ffh = load ptr, ptr @__tcb_free
  store ptr %ffh, ptr %fal  ; RM 9.4: dies with its master, block reused
  store ptr %ft, ptr @__tcb_free
  br label %floop
pop:
  %pp = getelementptr i8, ptr %rec, i64 8  ; Master_Record.ENCLOSING_MASTER
  %prev = load ptr, ptr %pp
  store ptr %prev, ptr @__master_chain
  %flh = load ptr, ptr @__master_free
  store ptr %flh, ptr %pp  ; freelist threads the enclosing link
  store ptr %rec, ptr @__master_free
  ret void
}

; the dependents of a master re-test their terminate condition when
; the master's state moves: at its completion, and when its awake
; count reaches zero
define linkonce_odr void @__ada_master_signal_dependents(ptr %rec) {
entry:
  %hp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load atomic ptr, ptr %hp acquire, align 8
  br label %loop
loop:
  %dep = phi ptr [ %head, %entry ], [ %next, %body ]
  %end = icmp eq ptr %dep, null
  br i1 %end, label %out, label %body
body:
  call void @__ada_task_signal(ptr %dep)
  %np = getelementptr i8, ptr %dep, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %next = load ptr, ptr %np
  br label %loop
out:
  ret void
}

define linkonce_odr void @__ada_master_complete(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  %fp = getelementptr i8, ptr %rec, i64 48  ; Master_Record.DONE
  store i8 1, ptr %fp
  call void @__ada_master_signal_dependents(ptr %rec)
  call void @__ada_rt_unlock()
  ret void
}

define linkonce_odr ptr @__ada_master_current() {
entry:
  %rec = load ptr, ptr @__master_chain
  ret ptr %rec
}

define linkonce_odr void @__ada_master_unwind(ptr %saved) {
entry:
  br label %check
check:
  %cur = call ptr @__ada_master_current()
  %atsaved = icmp eq ptr %cur, %saved
  br i1 %atsaved, label %done, label %chknull
chknull:
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %done, label %flag
flag:
  call void @__ada_master_complete(ptr %cur)  ; master complete (unwind)
  br label %complete_pass
complete_pass:
  call void @__ada_rt_lock()
  %headp = getelementptr i8, ptr %cur, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  br label %cloop
cloop:
  %ctcb = phi ptr [ %head, %complete_pass ], [ %cnext, %cstep ]
  %cdone = icmp eq ptr %ctcb, null
  br i1 %cdone, label %join_pass, label %cbody
cbody:
  %ctid_slot = getelementptr i8, ptr %ctcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %ctid = load ptr, ptr %ctid_slot
  %unactivated = icmp eq ptr %ctid, null
  br i1 %unactivated, label %cmark, label %cstep
cmark:
  call void @__ada_task_complete(ptr %ctcb, i8 1)  ; completed without activation, hence terminated
  br label %cstep
cstep:
  %cnp = getelementptr i8, ptr %ctcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %cnext = load ptr, ptr %cnp
  br label %cloop
join_pass:
  call void @__ada_rt_unlock()
  br label %jloop
jloop:
  %jtcb = phi ptr [ %head, %join_pass ], [ %jnext, %jbody ]
  %jdone = icmp eq ptr %jtcb, null
  br i1 %jdone, label %pop, label %jbody
jbody:
  call void @__ada_task_join(ptr %jtcb)
  %jnp = getelementptr i8, ptr %jtcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %jnext = load ptr, ptr %jnp
  br label %jloop
pop:
  call void @__ada_master_release(ptr %cur)
  br label %check
done:
  ret void
}

define linkonce_odr void @__ada_task_join(ptr %tcb) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %done, label %chk
chk:
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %peek = load ptr, ptr %tid_slot
  %pn = icmp eq ptr %peek, null
  br i1 %pn, label %done, label %claim
claim:
  call void @__ada_rt_lock()
  %tid = load ptr, ptr %tid_slot
  store ptr null, ptr %tid_slot  ; claimed
  call void @__ada_rt_unlock()
  %tn = icmp eq ptr %tid, null
  br i1 %tn, label %done, label %join
join:
  %_thdn = atomicrmw sub ptr @__ada_task_threads, i32 1 monotonic
  call void @__ada_rt_thread_join(ptr %tid)
  br label %done
done:
  ret void
}

; ---- Protected objects (RM 9.4/9.5): one lock word per object, a
;      shared read lock for functions, one arrival-ordered entry queue
;      and a static per-type table of barrier/body pairs
define linkonce_odr void @__ada_prot_init(ptr %po, ptr %frame, ptr %table) nounwind {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  store i32 0, ptr %lw
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  store i32 0, ptr %lp
  %sp = getelementptr i8, ptr %po, i64 8  ; Protected_Header.OBJECT
  store ptr %po, ptr %sp
  %fp = getelementptr i8, ptr %po, i64 16  ; Protected_Header.PARENT_FRAME
  store ptr %frame, ptr %fp
  %tp = getelementptr i8, ptr %po, i64 24  ; Protected_Header.ENTRY_TABLE
  store ptr %table, ptr %tp
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  store ptr null, ptr %qp
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  store i8 0, ptr %dp
  ret void
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"


@sparrow__encoding__empty = external global ptr

; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_bytes_s2392387959({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__from_unicode_s3598436260({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__encode_latin_1_s2709313561({ptr, ptr})
declare void @sparrow__encoding__decode_latin_1_s4118059809({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)
declare void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
declare i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__image_s3903280918(i64)
declare {ptr, ptr} @sparrow__strings__image_s4000210170(i32)
declare i64 @sparrow__strings__value_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64)
declare {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64, i32)
declare i8 @sparrow__strings__to_lower_s3252237061(i8)
declare i8 @sparrow__strings__to_upper_s3252237061(i8)
declare {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_upper_s2511072277({ptr, ptr})
declare i32 @sparrow__strings__index_s3792999481({ptr, ptr}, {ptr, ptr}, i8)
declare i32 @sparrow__strings__index_s4229855066({ptr, ptr}, {ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__index_s2386504720({ptr, ptr}, i8, i8)
declare i32 @sparrow__strings__count_s3374516824({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__strings__head_s2408407475({ptr, ptr}, i32, i8)
declare {ptr, ptr} @sparrow__strings__tail_s2408407475({ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__hash_s2236311633({ptr, ptr})
declare i32 @sparrow__strings__hash_case_insensitive_s2236311633({ptr, ptr})
declare i8 @sparrow__strings__equal_case_insensitive_s3429916118({ptr, ptr}, {ptr, ptr})
@sparrow__strings__null_str_unbound = external global ptr
declare ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr nonnull readonly dereferenceable(24))
declare i32 @sparrow__strings__length_s4131204560(ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings__element_s3832266087(ptr nonnull readonly dereferenceable(24), i32)
declare {ptr, ptr} @sparrow__strings__slice_s2760011317(ptr nonnull readonly dereferenceable(24), i32, i32)
declare i32 @sparrow__strings__index_s3788277989(ptr nonnull readonly dereferenceable(24), {ptr, ptr}, i32)
declare ptr @sparrow__strings___26_s2719742189(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s2497048015(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare ptr @sparrow__strings___26_s3641713379({ptr, ptr}, ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s3229269726(ptr nonnull readonly dereferenceable(24), i8)
declare i8 @sparrow__strings___3d_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings___3d_s3858517824(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare i8 @sparrow__strings___3c_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__append_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__append_s3950783022(ptr nonnull dereferenceable(24), i8)
declare void @sparrow__strings__append_s2483277851(ptr nonnull dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__set_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__replace_element_s3385204551(ptr nonnull dereferenceable(24), i32, i8)
declare void @sparrow__strings__delete_s3761450613(ptr nonnull dereferenceable(24), i32, i32)
declare void @sparrow__strings__insert_s2831483686(ptr nonnull dereferenceable(24), i32, {ptr, ptr})
declare i32 @sparrow__strings__hash_s2897655487(ptr nonnull readonly dereferenceable(24))

  ; [sparrow-json.ads:19:4]
  ; CONST No_Node : i32
@sparrow__json__no_node = linkonce_odr constant i32 0
  ; [sparrow-json.ads:20:4]
  ; CONST Root : i32
@sparrow__json__root = linkonce_odr constant i32 1
  ; [sparrow-json.ads:22:4]
  ; CONST Max_Depth : i32
  ; [sparrow-json.ads:30:4]
  ; CONST Default_Options : ptr
@sparrow__json__default_options = global [1 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Has
  ; [sparrow-json.ads:79:4]
; ============================================================
define i8 @sparrow__json__has_s3925802151(ptr nonnull readonly %p0, {ptr, ptr} %p1, i32 %p2) inlinehint {
entry:
  %path_s11913 = alloca {ptr, ptr}
  %from_s11914 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2, label %L1, !prof !1  ; stack extent probe
L1:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2
L2:
  %this_s11912 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s11913
  store i32 %p2, ptr %from_s11914
  ; [sparrow-json.ads:80:31]
  ; RETURN from Has
  ; apply Find (function)
  %t6 = load {ptr, ptr}, ptr %path_s11913
  %t7 = load i32, ptr %from_s11914, !range !7
  %t8 = call i32 @sparrow__json__find_s2785186249(ptr %this_s11912, {ptr, ptr} %t6, i32 %t7)
  %t10 = icmp ne i32 %t8, 0
  %t11 = zext i1 %t10 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t11
}

  ; [sparrow-json.ads:115:4]
  ; CONST Max_Rule_Path : i32

; ============================================================
; FUNCTION Is_Valid
  ; [sparrow-json.ads:189:4]
; ============================================================
define i8 @sparrow__json__is_valid_s2705485922(ptr nonnull readonly %p0) inlinehint nounwind uwtable {
entry:
  %this_s11943 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.ads:189:63]
  ; RETURN from Is_Valid
  %t6 = getelementptr i8, ptr %this_s11943, i64 0
  %t7 = load i32, ptr %t6  ; instance discriminant
  %t8 = sext i32 %t7 to i64
  %t9 = getelementptr i8, ptr %this_s11943, i64 4
  %t10 = load i32, ptr %t9  ; instance discriminant
  %t11 = sext i32 %t10 to i64
  %t14 = add i64 0, 4
  %t16 = add i64 %t14, 4
  %t18 = add i64 %t16, 16
  %t20 = add i64 %t18, 4
  %t23 = sext i64 1 to i128
  %t24 = sext i64 %t11 to i128
  %t25 = sub i128 %t24, %t23
  %t26 = add i128 %t25, 1
  %t27 = icmp sgt i128 %t23, %t24
  %t28 = select i1 %t27, i128 0, i128 %t26
  %t29 = trunc i128 %t28 to i64
  %t30 = mul i64 1, %t29
  %t31 = add i64 %t20, %t30
  %t33 = add i64 %t31, 4
  %t34 = getelementptr i8, ptr %this_s11943, i64 %t33  ; placed field
  %t35 = load i8, ptr %t34  ; .Parsed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t35
}


; ============================================================
; PROCEDURE Initialize
  ; [sparrow-json.adb:9:4]
; ============================================================
define void @sparrow__json__initialize_s3745807643(ptr nonnull noalias nocapture %p0) {
entry:
  %t33 = alloca i64  ; element index
  %this_s11948 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.adb:11:7]
  ; ASSIGN .Nodes :=
  %t6 = getelementptr i8, ptr %this_s11948, i64 12  ; field
  %t9 = getelementptr i8, ptr %this_s11948, i64 0  ; field
  %t10 = load i32, ptr %t9  ; .Node_Capacity
  %t11 = icmp sgt i32 1, %t10
  br i1 %t11, label %L7, label %L8
L8:
  %t14 = icmp sge i32 1, 1
  %t15 = icmp sle i32 1, 1048576
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L10, label %L9, !prof !1
L9:
  br label %L11
L11:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L10:
  %t20 = icmp sge i32 %t10, 1
  %t21 = icmp sle i32 %t10, 1048576
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L13, label %L12, !prof !1
L12:
  br label %L11  ; bound check
L13:
  br label %L7
L7:
  %t23 = sext i32 1 to i64
  %t24 = sext i32 %t10 to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = mul i64 %t28, 25  ; * element size
  %t30 = add i64 %t29, 8  ; the bounds lead the elements
  %t31 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__json__node_array_access, i64 %t30)  ; collection pool
  %t32 = getelementptr i8, ptr %t31, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t32, i8 0, i64 %t29, i1 false)  ; array defaults
  %t35 = icmp uge i64 0, %t28
  br i1 %t35, label %L17, label %L14, !prof !5  ; -> loop.exit / loop.init
L14:
  store i64 0, ptr %t33
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L15
L15:
  %t37 = load i64, ptr %t33
  %t38 = mul i64 %t37, 25
  %t39 = getelementptr i8, ptr %t32, i64 %t38
  %t41 = getelementptr i8, ptr %t39, i64 0  ; Of_Kind default
  store i8 0, ptr %t41
  %t43 = getelementptr i8, ptr %t39, i64 17  ; First_Child default
  store i32 0, ptr %t43
  %t45 = getelementptr i8, ptr %t39, i64 21  ; Next_Sibling default
  store i32 0, ptr %t45
  %t46 = getelementptr i8, ptr %t39, i64 1  ; Key
  %t47 = add i32 0, 1
  %t50 = icmp sge i32 %t47, 1
  %t51 = icmp sle i32 %t47, 2147483647
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L19, label %L18, !prof !1
L18:
  br label %L11  ; bound check
L19:
  %t53 = getelementptr i8, ptr %t46, i64 0  ; First default
  store i32 %t47, ptr %t53
  %t54 = add i32 0, 0
  %t57 = icmp sge i32 %t54, 0
  %t58 = icmp sle i32 %t54, 2147483647
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L21, label %L20, !prof !1
L20:
  br label %L11  ; bound check
L21:
  %t60 = getelementptr i8, ptr %t46, i64 4  ; Last default
  store i32 %t54, ptr %t60
  %t61 = getelementptr i8, ptr %t39, i64 9  ; Value
  %t62 = add i32 0, 1
  %t65 = icmp sge i32 %t62, 1
  %t66 = icmp sle i32 %t62, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L23, label %L22, !prof !1
L22:
  br label %L11  ; bound check
L23:
  %t68 = getelementptr i8, ptr %t61, i64 0  ; First default
  store i32 %t62, ptr %t68
  %t69 = add i32 0, 0
  %t72 = icmp sge i32 %t69, 0
  %t73 = icmp sle i32 %t69, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L25, label %L24, !prof !1
L24:
  br label %L11  ; bound check
L25:
  %t75 = getelementptr i8, ptr %t61, i64 4  ; Last default
  store i32 %t69, ptr %t75
  br label %L16
L16:
  %t76 = add nuw i64 %t37, 1
  store i64 %t76, ptr %t33
  %t77 = icmp ult i64 %t76, %t28
  br i1 %t77, label %L15, label %L17
L17:
  %a1.first.addr = getelementptr inbounds i32, ptr %t31, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %t31, i32 1
  store i32 %t10, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t31, 1
  store {ptr, ptr} %fat, ptr %t6  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-json.adb:14:4]
; ============================================================
define void @sparrow__json__finalize_s3745807643(ptr nonnull noalias %p0) {
entry:
  %this_s11949 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.adb:16:7]
  ; CALL Free
  ; apply Free (procedure)
  %t6 = getelementptr i8, ptr %this_s11949, i64 12  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t6
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t9 = icmp eq ptr %a.data, null
  br i1 %t9, label %L28, label %L29
L29:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  %t21 = icmp slt i64 %t20, 0
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 25  ; * element size
  %t24 = add i64 %t23, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__json__node_array_access, ptr %a.bounds, i64 %t24)
  br label %L28
L28:
  store {ptr, ptr} zeroinitializer, ptr %t6
  ret void
}


; ============================================================
; PROCEDURE Parse
  ; [sparrow-json.adb:23:4]
; ============================================================
define void @sparrow__json__parse_s2921517333(ptr nonnull %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2, ptr nonnull readonly dereferenceable(1) %p3) {
entry:
  %__frame_base = alloca i8, i64 56, align 16
  %next_s11954 = getelementptr i8, ptr %__frame_base, i64 40  ; Next in the activation record
  %failed_s11955 = getelementptr i8, ptr %__frame_base, i64 44  ; Failed in the activation record
  %top_s11999 = alloca i32
  %t104 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L31, label %L30, !prof !1  ; stack extent probe
L30:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L31
L31:
  ; Frame for nested function access
  %this_s11950 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  %source_s11951 = getelementptr i8, ptr %__frame_base, i64 16
  store {ptr, ptr} %p1, ptr %source_s11951
  %valid_s11952 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %options_s11953 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %__frame_base, i64 32
  store ptr %p3, ptr %t6
  ; [sparrow-json.adb:29:7]
  ; VAR Next : i32
  %t8 = load {ptr, ptr}, ptr %source_s11951
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %next_s11954
  ; [sparrow-json.adb:30:7]
  ; VAR Failed : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %failed_s11955
  store i1 true, ptr @at_end_s11956.elab  ; At_End body elaborated
  store i1 true, ptr @current_s11957.elab  ; Current body elaborated
  store i1 true, ptr @sizes_hold_s11958.elab  ; Sizes_Hold body elaborated
  store i1 true, ptr @expect_s11959.elab  ; Expect body elaborated
  store i1 true, ptr @skip_whitespace_s11961.elab  ; Skip_Whitespace body elaborated
  store i1 true, ptr @put_s11962.elab  ; Put body elaborated
  store i1 true, ptr @put_utf8_s11965.elab  ; Put_Utf8 body elaborated
  store i1 true, ptr @hex_quad_s11969.elab  ; Hex_Quad body elaborated
  store i1 true, ptr @unicode_escape_s11973.elab  ; Unicode_Escape body elaborated
  store i1 true, ptr @parse_string_s11976.elab  ; Parse_String body elaborated
  store i1 true, ptr @new_node_s11980.elab  ; New_Node body elaborated
  store i1 true, ptr @parse_literal_s11983.elab  ; Parse_Literal body elaborated
  store i1 true, ptr @parse_number_s11987.elab  ; Parse_Number body elaborated
  store i1 true, ptr @parse_value_s11992.elab  ; Parse_Value body elaborated
  ; [sparrow-json.adb:464:7]
  ; VAR Top : i32
  ; [sparrow-json.adb:466:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s11952  ; assignment
  ; [sparrow-json.adb:467:7]
  ; ASSIGN .Parsed :=
  %t16 = getelementptr i8, ptr %this_s11950, i64 0
  %t17 = load i32, ptr %t16  ; instance discriminant
  %t18 = sext i32 %t17 to i64
  %t19 = getelementptr i8, ptr %this_s11950, i64 4
  %t20 = load i32, ptr %t19  ; instance discriminant
  %t21 = sext i32 %t20 to i64
  %t24 = add i64 0, 4
  %t26 = add i64 %t24, 4
  %t28 = add i64 %t26, 16
  %t30 = add i64 %t28, 4
  %t33 = sext i64 1 to i128
  %t34 = sext i64 %t21 to i128
  %t35 = sub i128 %t34, %t33
  %t36 = add i128 %t35, 1
  %t37 = icmp sgt i128 %t33, %t34
  %t38 = select i1 %t37, i128 0, i128 %t36
  %t39 = trunc i128 %t38 to i64
  %t40 = mul i64 1, %t39
  %t41 = add i64 %t30, %t40
  %t43 = add i64 %t41, 4
  %t44 = getelementptr i8, ptr %this_s11950, i64 %t43  ; placed field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t44  ; assignment
  ; [sparrow-json.adb:468:7]
  ; IF statement
  ; -- evaluate condition
  %t47 = load {ptr, ptr}, ptr %source_s11951
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t53 = sext i32 %a1.first.50 to i64
  %t54 = sext i32 %a1.last to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = add i32 0, 0
  %t61 = sext i32 %t59 to i64
  %t60 = icmp eq i64 %t58, %t61
  %t62 = zext i1 %t60 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L33, label %L34  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L33:
  ; [sparrow-json.adb:469:10]
  ; RETURN from Parse
  ret void
L34:
  br label %L32
  ; -- END IF
L32:
  ; [sparrow-json.adb:472:7]
  ; ASSIGN .Node_Total :=
  %t65 = getelementptr i8, ptr %this_s11950, i64 28  ; field
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t66, ptr %t65  ; assignment
  ; [sparrow-json.adb:473:7]
  ; ASSIGN .Text_Length :=
  %t68 = getelementptr i8, ptr %this_s11950, i64 0
  %t69 = load i32, ptr %t68  ; instance discriminant
  %t70 = sext i32 %t69 to i64
  %t71 = getelementptr i8, ptr %this_s11950, i64 4
  %t72 = load i32, ptr %t71  ; instance discriminant
  %t73 = sext i32 %t72 to i64
  %t76 = add i64 0, 4
  %t78 = add i64 %t76, 4
  %t80 = add i64 %t78, 16
  %t82 = add i64 %t80, 4
  %t85 = sext i64 1 to i128
  %t86 = sext i64 %t73 to i128
  %t87 = sub i128 %t86, %t85
  %t88 = add i128 %t87, 1
  %t89 = icmp sgt i128 %t85, %t86
  %t90 = select i1 %t89, i128 0, i128 %t88
  %t91 = trunc i128 %t90 to i64
  %t92 = mul i64 1, %t91
  %t93 = add i64 %t82, %t92
  %t94 = getelementptr i8, ptr %this_s11950, i64 %t93  ; placed field
  %t95 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t95, ptr %t94  ; assignment
  ; [sparrow-json.adb:474:7]
  ; CALL Parse_Value
  ; apply Parse_Value (procedure)
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L36, label %L35, !prof !1
L35:
  br label %L37
L37:
  %t102 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t102)  ; bound check
  unreachable
L36:
  %t105 = load i32, ptr %top_s11999
  store i32 %t105, ptr %t104  ; copy-in
  call void @parse_value_s11992(ptr %__frame_base, i32 %t96, ptr %t104)
  %t106 = load i32, ptr %t104  ; copy-out
  %t109 = icmp sge i32 %t106, 0
  %t110 = icmp sle i32 %t106, 1048576
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L39, label %L38, !prof !1
L38:
  br label %L37  ; bound check
L39:
  store i32 %t106, ptr %top_s11999  ; OUT param copy-back
  ; [sparrow-json.adb:475:7]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__frame_base)
  ; [sparrow-json.adb:476:7]
  ; ASSIGN Valid :=
  %t112 = load i8, ptr %failed_s11955
  %t114 = icmp ne i8 %t112, 0
  %t115 = xor i1 %t114, 1
  %t113 = zext i1 %t115 to i8
  %t116 = icmp ne i8 %t113, 0
  br label %Landthen_check42
Landthen_check42:
  br i1 %t116, label %Landthen_right40, label %Landthen_done41
Landthen_right40:
  %t117 = call i8 @at_end_s11956(ptr %__frame_base)
  %t118 = icmp ne i8 %t117, 0
  br label %Landthen_merge43
Landthen_merge43:
  br label %Landthen_done41
Landthen_done41:
  %t119 = phi i1 [ false, %Landthen_check42 ], [ %t118, %Landthen_merge43 ]
  %t120 = zext i1 %t119 to i8
  %t121 = icmp ne i8 %t120, 0
  br label %Landthen_check46
Landthen_check46:
  br i1 %t121, label %Landthen_right44, label %Landthen_done45
Landthen_right44:
  %t122 = load i32, ptr %top_s11999
  %t124 = icmp eq i32 %t122, 1
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br label %Landthen_merge47
Landthen_merge47:
  br label %Landthen_done45
Landthen_done45:
  %t127 = phi i1 [ false, %Landthen_check46 ], [ %t126, %Landthen_merge47 ]
  %t128 = zext i1 %t127 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t128, ptr %valid_s11952  ; assignment
  ; [sparrow-json.adb:477:7]
  ; ASSIGN .Parsed :=
  %t131 = getelementptr i8, ptr %this_s11950, i64 0
  %t132 = load i32, ptr %t131  ; instance discriminant
  %t133 = sext i32 %t132 to i64
  %t134 = getelementptr i8, ptr %this_s11950, i64 4
  %t135 = load i32, ptr %t134  ; instance discriminant
  %t136 = sext i32 %t135 to i64
  %t139 = add i64 0, 4
  %t141 = add i64 %t139, 4
  %t143 = add i64 %t141, 16
  %t145 = add i64 %t143, 4
  %t148 = sext i64 1 to i128
  %t149 = sext i64 %t136 to i128
  %t150 = sub i128 %t149, %t148
  %t151 = add i128 %t150, 1
  %t152 = icmp sgt i128 %t148, %t149
  %t153 = select i1 %t152, i128 0, i128 %t151
  %t154 = trunc i128 %t153 to i64
  %t155 = mul i64 1, %t154
  %t156 = add i64 %t145, %t155
  %t158 = add i64 %t156, 4
  %t159 = getelementptr i8, ptr %this_s11950, i64 %t158  ; placed field
  %t160 = load i8, ptr %valid_s11952, !range !8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t160, ptr %t159  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Parse_Value (nested)
  ; [sparrow-json.adb:369:7]
; ============================================================
define internal void @parse_value_s11992(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) {
entry:
  %depth_s11993 = alloca i32
  %closing_s11995 = alloca i8, align 2
  %previous_s11996 = alloca i32
  %child_s11997 = alloca i32
  %key_s11998 = alloca [8 x i8], align 8  ; record type
  %t60 = alloca i32  ; copy-in/copy-out temp
  %t116 = alloca [8 x i8]  ; record aggregate
  %t154 = alloca i32  ; copy-in/copy-out temp
  %t292 = alloca i32  ; copy-in/copy-out temp
  %t340 = alloca i32  ; copy-in/copy-out temp
  %t353 = alloca i32  ; copy-in/copy-out temp
  %t366 = alloca i32  ; copy-in/copy-out temp
  %t375 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L49, label %L48, !prof !1  ; stack extent probe
L48:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L49
L49:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i32 %p0, ptr %depth_s11993
  %item_s11994 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:371:10]
  ; VAR Closing : i8
  ; [sparrow-json.adb:372:10]
  ; VAR Previous : i32
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %previous_s11996
  ; [sparrow-json.adb:373:10]
  ; VAR Child : i32
  ; [sparrow-json.adb:374:10]
  ; VAR Key : ptr
  %t7 = getelementptr i8, ptr %key_s11998, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 8, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %key_s11998, i64 0
  %t9 = add i32 0, 1
  %t12 = icmp sge i32 %t9, 1
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L51, label %L50, !prof !1
L50:
  br label %L52
L52:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L51:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; First default
  store i32 %t9, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L54, label %L53, !prof !1
L53:
  br label %L52  ; bound check
L54:
  %t23 = getelementptr i8, ptr %t8, i64 4  ; Last default
  store i32 %t17, ptr %t23
  ; [sparrow-json.adb:376:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11994  ; assignment
  ; [sparrow-json.adb:377:10]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:378:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load i8, ptr %__frame.failed_s11955
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_check58
Lorelse_check58:
  br i1 %t27, label %Lorelse_done57, label %Lorelse_right56
Lorelse_right56:
  %t28 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge59
Lorelse_merge59:
  br label %Lorelse_done57
Lorelse_done57:
  %t30 = phi i1 [ true, %Lorelse_check58 ], [ %t29, %Lorelse_merge59 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-json.adb:379:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:380:13]
  ; RETURN from Parse_Value
  ret void
L61:
  br label %L55
  ; -- END IF
L55:
  ; [sparrow-json.adb:383:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t35 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 7 alternative(s): 17 switch entry(s), 0 range compare(s)
  switch i8 %t35, label %L69 [ i8 123, label %L63 i8 91, label %L63 i8 34, label %L64 i8 116, label %L65 i8 102, label %L66 i8 110, label %L67 i8 45, label %L68 i8 48, label %L68 i8 49, label %L68 i8 50, label %L68 i8 51, label %L68 i8 52, label %L68 i8 53, label %L68 i8 54, label %L68 i8 55, label %L68 i8 56, label %L68 i8 57, label %L68 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L63)
L63:
  ; [sparrow-json.adb:385:16]
  ; ASSIGN Closing :=
  ; [sparrow-json.adb:385:28]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t36 = call i8 @current_s11957(ptr %__parent_frame)
  %t37 = add i8 0, 123
  %t38 = icmp eq i8 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L71, label %L72  ; IF expression condition
L71:
  %t41 = add i8 0, 125
  br label %L73
L73:
  br label %L70
L72:
  %t42 = add i8 0, 93
  br label %L74
L74:
  br label %L70
L70:
  %t43 = phi i8 [ %t41, %L73 ], [ %t42, %L74 ]
  %t47 = zext i8 %t43 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 255
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L76, label %L75, !prof !1
L75:
  br label %L52  ; bound check
L76:
  store i8 %t43, ptr %closing_s11995  ; assignment
  ; [sparrow-json.adb:386:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  ; [sparrow-json.adb:386:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t51 = load i8, ptr %closing_s11995
  %t52 = add i8 0, 125
  %t53 = icmp eq i8 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L78, label %L79  ; IF expression condition
L78:
  br label %L80
L80:
  br label %L77
L79:
  br label %L81
L81:
  br label %L77
L77:
  %t58 = phi i8 [ 6, %L80 ], [ 5, %L81 ]
  %t61 = load i32, ptr %item_s11994
  store i32 %t61, ptr %t60  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 %t58, ptr %t60)
  %t62 = load i32, ptr %t60  ; copy-out
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 1048576
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L83, label %L82, !prof !1
L82:
  br label %L52  ; bound check
L83:
  store i32 %t62, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:387:16]
  ; IF statement
  ; -- evaluate condition
  %t68 = load i8, ptr %__frame.failed_s11955
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L85, label %L86  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L85:
  ; [sparrow-json.adb:388:19]
  ; RETURN from Parse_Value
  ret void
L86:
  br label %L84
  ; -- END IF
L84:
  ; [sparrow-json.adb:391:16]
  ; ASSIGN Next :=
  %t70 = load i32, ptr %__frame.next_s11954
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L87, label %L88, !prof !0
L87:
  br label %L52  ; arithmetic overflow
L88:
  %t79 = icmp sge i32 %t74, 1
  %t80 = icmp sle i32 %t74, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L90, label %L89, !prof !1
L89:
  br label %L52  ; bound check
L90:
  store i32 %t74, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:392:16]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:393:16]
  ; IF statement
  ; -- evaluate condition
  %t82 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t84 = icmp ne i8 %t82, 0
  %t85 = xor i1 %t84, 1
  %t83 = zext i1 %t85 to i8
  %t86 = icmp ne i8 %t83, 0
  br label %Landthen_check94
Landthen_check94:
  br i1 %t86, label %Landthen_right92, label %Landthen_done93
Landthen_right92:
  %t87 = call i8 @current_s11957(ptr %__parent_frame)
  %t88 = load i8, ptr %closing_s11995
  %t89 = icmp eq i8 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br label %Landthen_merge95
Landthen_merge95:
  br label %Landthen_done93
Landthen_done93:
  %t92 = phi i1 [ false, %Landthen_check94 ], [ %t91, %Landthen_merge95 ]
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L96, label %L97  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L96:
  ; [sparrow-json.adb:394:19]
  ; ASSIGN Next :=
  %t95 = load i32, ptr %__frame.next_s11954
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L98, label %L99, !prof !0
L98:
  br label %L52  ; arithmetic overflow
L99:
  %t104 = icmp sge i32 %t99, 1
  %t105 = icmp sle i32 %t99, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L101, label %L100, !prof !1
L100:
  br label %L52  ; bound check
L101:
  store i32 %t99, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:395:19]
  ; RETURN from Parse_Value
  ret void
L97:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-json.adb:398:16]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
  ; -- loop header (L102)
L102:
  br label %L103
  ; -- loop body (L103)
L103:
  ; [sparrow-json.adb:399:19]
  ; IF statement
  ; -- evaluate condition
  %t108 = load i32, ptr %depth_s11993, !range !9
  %t110 = icmp eq i32 %t108, 64
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-json.adb:400:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:401:22]
  ; RETURN from Parse_Value
  ret void
L107:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-json.adb:404:19]
  ; ASSIGN Key :=
  %t117 = getelementptr i8, ptr %t116, i64 0  ; field
  %t118 = add i32 0, 1
  %t121 = icmp sge i32 %t118, 1
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L109, label %L108, !prof !1
L108:
  br label %L52  ; bound check
L109:
  store i32 %t118, ptr %t117
  %t124 = getelementptr i8, ptr %t116, i64 4  ; field
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L111, label %L110, !prof !1
L110:
  br label %L52  ; bound check
L111:
  store i32 %t125, ptr %t124
  call void @llvm.memmove.p0.p0.i64(ptr %key_s11998, ptr %t116, i64 8, i1 false)
  ; [sparrow-json.adb:405:19]
  ; IF statement
  ; -- evaluate condition
  %t132 = load i8, ptr %closing_s11995
  %t133 = add i8 0, 125
  %t134 = icmp eq i8 %t132, %t133
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L113, label %L114  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L113:
  ; [sparrow-json.adb:406:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:407:22]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:408:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:409:22]
  ; CALL Expect
  ; apply Expect (procedure)
  %t138 = add i8 0, 58
  %t141 = zext i8 %t138 to i32
  %t142 = icmp sge i32 %t141, 0
  %t143 = icmp sle i32 %t141, 255
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L116, label %L115, !prof !1
L115:
  br label %L52  ; bound check
L116:
  call void @expect_s11959(ptr %__parent_frame, i8 %t138)
  ; [sparrow-json.adb:410:22]
  ; IF statement
  ; -- evaluate condition
  %t145 = load i8, ptr %__frame.failed_s11955
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-json.adb:411:25]
  ; RETURN from Parse_Value
  ret void
L119:
  br label %L117
  ; -- END IF
L117:
  br label %L112
L114:
  br label %L112
  ; -- END IF
L112:
  ; [sparrow-json.adb:415:19]
  ; CALL Parse_Value
  ; apply Parse_Value (procedure)
  %t147 = load i32, ptr %depth_s11993, !range !9
  %t148 = add i32 0, 1
  %t150 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t147, i32 %t148)
  %t151 = extractvalue {i32, i1} %t150, 0
  %t152 = extractvalue {i32, i1} %t150, 1
  br i1 %t152, label %L120, label %L121, !prof !0
L120:
  br label %L52  ; arithmetic overflow
L121:
  %t155 = load i32, ptr %child_s11997
  store i32 %t155, ptr %t154  ; copy-in
  call void @parse_value_s11992.rec1(ptr %__parent_frame, i32 %t151, ptr %t154)
  %t156 = load i32, ptr %t154  ; copy-out
  %t159 = icmp sge i32 %t156, 0
  %t160 = icmp sle i32 %t156, 1048576
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L123, label %L122, !prof !1
L122:
  br label %L52  ; bound check
L123:
  store i32 %t156, ptr %child_s11997  ; OUT param copy-back
  ; [sparrow-json.adb:416:19]
  ; IF statement
  ; -- evaluate condition
  %t162 = load i8, ptr %__frame.failed_s11955
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-json.adb:417:22]
  ; RETURN from Parse_Value
  ret void
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-json.adb:420:19]
  ; ASSIGN .Key :=
  %t165 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t166 = load {ptr, ptr}, ptr %t165  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t166, 0
  %a.bounds = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t173 = icmp eq ptr %a.data, null
  br i1 %t173, label %L127, label %L128, !prof !0
L127:
  br label %L52  ; access check (null dereference)
L128:
  %t174 = load i32, ptr %child_s11997
  %a.last = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first to i64
  %t177 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L129, label %L130, !prof !0
L129:
  br label %L52  ; index check failed
L130:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t188 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t188, ptr %key_s11998, i64 8, i1 false)
  ; [sparrow-json.adb:421:19]
  ; IF statement
  ; -- evaluate condition
  %t191 = load i32, ptr %previous_s11996, !range !7
  %t193 = icmp eq i32 %t191, 0
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-json.adb:422:22]
  ; ASSIGN .First_Child :=
  %t197 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t198 = load {ptr, ptr}, ptr %t197  ; .Nodes
  %a.data.199 = extractvalue {ptr, ptr} %t198, 0
  %a.bounds.200 = extractvalue {ptr, ptr} %t198, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.200, i32 1
  %a1.last.204 = load i32, ptr %a1.last.addr.203
  %t205 = icmp eq ptr %a.data.199, null
  br i1 %t205, label %L134, label %L135, !prof !0
L134:
  br label %L52  ; access check (null dereference)
L135:
  %t206 = load i32, ptr %item_s11994
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.202 to i64
  %t209 = sext i32 %a1.last.204 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L136, label %L137, !prof !0
L136:
  br label %L52  ; index check failed
L137:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.202 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds [25 x i8], ptr %a.data.199, i64 %elt.offset.218  ; &A (I) (composite component)
  %t220 = getelementptr i8, ptr %a.elt.addr.219, i64 17  ; field
  %t221 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t221, ptr %t220  ; assignment
  br label %L131
L133:
  ; -- ELSE branch
  ; [sparrow-json.adb:424:22]
  ; ASSIGN .Next_Sibling :=
  %t223 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t224 = load {ptr, ptr}, ptr %t223  ; .Nodes
  %a.data.225 = extractvalue {ptr, ptr} %t224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp eq ptr %a.data.225, null
  br i1 %t231, label %L138, label %L139, !prof !0
L138:
  br label %L52  ; access check (null dereference)
L139:
  %t232 = load i32, ptr %previous_s11996, !range !7
  %a.last.233 = sext i32 %t232 to i64
  %t234 = sext i32 %a1.first.228 to i64
  %t235 = sext i32 %a1.last.230 to i64
  %index.offset.236 = sub i64 %a.last.233, %t234  ; index - first
  %t237 = sub i64 %t235, %t234
  %t238 = add i64 %t237, 1
  %t239 = icmp slt i64 %t238, 1
  %index.room.240 = select i1 %t239, i64 0, i64 %t238  ; the elements
  %index.outside.241 = icmp uge i64 %index.offset.236, %index.room.240
  br i1 %index.outside.241, label %L140, label %L141, !prof !0
L140:
  br label %L52  ; index check failed
L141:
  %t242 = sext i32 %t232 to i64
  %t243 = sext i32 %a1.first.228 to i64
  %elt.offset.244 = sub nsw i64 %t242, %t243  ; index - A'FIRST
  %a.elt.addr.245 = getelementptr inbounds [25 x i8], ptr %a.data.225, i64 %elt.offset.244  ; &A (I) (composite component)
  %t246 = getelementptr i8, ptr %a.elt.addr.245, i64 21  ; field
  %t247 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t247, ptr %t246  ; assignment
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-json.adb:426:19]
  ; ASSIGN Previous :=
  %t248 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t248, ptr %previous_s11996  ; assignment
  ; [sparrow-json.adb:428:19]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:429:19]
  ; IF statement
  ; -- evaluate condition
  %t250 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L143, label %L144  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L143:
  ; [sparrow-json.adb:430:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:431:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:432:19]
L144:
  %t254 = call i8 @current_s11957(ptr %__parent_frame)
  %t255 = load i8, ptr %closing_s11995
  %t256 = icmp eq i8 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L145, label %L146  ; ELSIF cond
L145:
  ; [sparrow-json.adb:433:22]
  ; ASSIGN Next :=
  %t259 = load i32, ptr %__frame.next_s11954
  %t260 = add i32 0, 1
  %t262 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t259, i32 %t260)
  %t263 = extractvalue {i32, i1} %t262, 0
  %t264 = extractvalue {i32, i1} %t262, 1
  br i1 %t264, label %L147, label %L148, !prof !0
L147:
  br label %L52  ; arithmetic overflow
L148:
  %t268 = icmp sge i32 %t263, 1
  %t269 = icmp sle i32 %t263, 2147483647
  %t270 = and i1 %t268, %t269
  br i1 %t270, label %L150, label %L149, !prof !1
L149:
  br label %L52  ; bound check
L150:
  store i32 %t263, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:434:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #2
  ; [sparrow-json.adb:435:19]
L146:
  %t271 = call i8 @current_s11957(ptr %__parent_frame)
  %t272 = add i8 0, 44
  %t273 = icmp ne i8 %t271, %t272
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L151, label %L152  ; ELSIF cond
L151:
  ; [sparrow-json.adb:436:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:437:22]
  ; RETURN from Parse_Value
  ret void
L152:
  br label %L142
  ; -- END IF
L142:
  ; [sparrow-json.adb:440:19]
  ; ASSIGN Next :=
  %t278 = load i32, ptr %__frame.next_s11954
  %t279 = add i32 0, 1
  %t281 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L153, label %L154, !prof !0
L153:
  br label %L52  ; arithmetic overflow
L154:
  %t287 = icmp sge i32 %t282, 1
  %t288 = icmp sle i32 %t282, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L156, label %L155, !prof !1
L155:
  br label %L52  ; bound check
L156:
  store i32 %t282, ptr %__frame.next_s11954  ; assignment
  ; -- back to loop header
  br label %L102
  ; -- END LOOP (L104)
L104:
  br label %L62
  ; -- alternative #2 body (L64)
L64:
  ; [sparrow-json.adb:443:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t293 = load i32, ptr %item_s11994
  store i32 %t293, ptr %t292  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 4, ptr %t292)
  %t294 = load i32, ptr %t292  ; copy-out
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 1048576
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L158, label %L157, !prof !1
L157:
  br label %L52  ; bound check
L158:
  store i32 %t294, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:444:16]
  ; IF statement
  ; -- evaluate condition
  %t300 = load i8, ptr %__frame.failed_s11955
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-json.adb:445:19]
  ; RETURN from Parse_Value
  ret void
L161:
  br label %L159
  ; -- END IF
L159:
  ; [sparrow-json.adb:447:16]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:448:16]
  ; IF statement
  ; -- evaluate condition
  %t303 = load i8, ptr %__frame.failed_s11955
  %t305 = icmp ne i8 %t303, 0
  %t306 = xor i1 %t305, 1
  %t304 = zext i1 %t306 to i8
  %t307 = icmp ne i8 %t304, 0
  br i1 %t307, label %L163, label %L164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L163:
  ; [sparrow-json.adb:449:19]
  ; ASSIGN .Value :=
  %t309 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t310 = load {ptr, ptr}, ptr %t309  ; .Nodes
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = icmp eq ptr %a.data.311, null
  br i1 %t317, label %L165, label %L166, !prof !0
L165:
  br label %L52  ; access check (null dereference)
L166:
  %t318 = load i32, ptr %item_s11994
  %a.last.319 = sext i32 %t318 to i64
  %t320 = sext i32 %a1.first.314 to i64
  %t321 = sext i32 %a1.last.316 to i64
  %index.offset.322 = sub i64 %a.last.319, %t320  ; index - first
  %t323 = sub i64 %t321, %t320
  %t324 = add i64 %t323, 1
  %t325 = icmp slt i64 %t324, 1
  %index.room.326 = select i1 %t325, i64 0, i64 %t324  ; the elements
  %index.outside.327 = icmp uge i64 %index.offset.322, %index.room.326
  br i1 %index.outside.327, label %L167, label %L168, !prof !0
L167:
  br label %L52  ; index check failed
L168:
  %t328 = sext i32 %t318 to i64
  %t329 = sext i32 %a1.first.314 to i64
  %elt.offset.330 = sub nsw i64 %t328, %t329  ; index - A'FIRST
  %a.elt.addr.331 = getelementptr inbounds [25 x i8], ptr %a.data.311, i64 %elt.offset.330  ; &A (I) (composite component)
  %t332 = getelementptr i8, ptr %a.elt.addr.331, i64 9  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t332, ptr %key_s11998, i64 8, i1 false)
  br label %L162
L164:
  br label %L162
  ; -- END IF
L162:
  br label %L62
  ; -- alternative #3 body (L65)
L65:
  ; [sparrow-json.adb:452:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t335 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t341 = load i32, ptr %item_s11994
  store i32 %t341, ptr %t340  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat, i8 1, ptr %t340)
  %t342 = load i32, ptr %t340  ; copy-out
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 1048576
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L170, label %L169, !prof !1
L169:
  br label %L52  ; bound check
L170:
  store i32 %t342, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #4 body (L66)
L66:
  ; [sparrow-json.adb:454:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t348 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %t348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr @.bnd2, 1
  %t354 = load i32, ptr %item_s11994
  store i32 %t354, ptr %t353  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.350, i8 2, ptr %t353)
  %t355 = load i32, ptr %t353  ; copy-out
  %t358 = icmp sge i32 %t355, 0
  %t359 = icmp sle i32 %t355, 1048576
  %t360 = and i1 %t358, %t359
  br i1 %t360, label %L172, label %L171, !prof !1
L171:
  br label %L52  ; bound check
L172:
  store i32 %t355, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #5 body (L67)
L67:
  ; [sparrow-json.adb:456:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t361 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.362 = insertvalue {ptr, ptr} undef, ptr %t361, 0
  %fat.363 = insertvalue {ptr, ptr} %fat.data.362, ptr @.bnd3, 1
  %t367 = load i32, ptr %item_s11994
  store i32 %t367, ptr %t366  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.363, i8 0, ptr %t366)
  %t368 = load i32, ptr %t366  ; copy-out
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 1048576
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L174, label %L173, !prof !1
L173:
  br label %L52  ; bound check
L174:
  store i32 %t368, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #6 body (L68)
L68:
  ; [sparrow-json.adb:458:16]
  ; CALL Parse_Number
  ; apply Parse_Number (procedure)
  %t376 = load i32, ptr %item_s11994
  store i32 %t376, ptr %t375  ; copy-in
  call void @parse_number_s11987(ptr %__parent_frame, ptr %t375)
  %t377 = load i32, ptr %t375  ; copy-out
  %t380 = icmp sge i32 %t377, 0
  %t381 = icmp sle i32 %t377, 1048576
  %t382 = and i1 %t380, %t381
  br i1 %t382, label %L176, label %L175, !prof !1
L175:
  br label %L52  ; bound check
L176:
  store i32 %t377, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #7 body (L69)
L69:
  ; [sparrow-json.adb:460:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L62
  ; -- END CASE (L62)
L62:
  ret void
}


; recursion copy 1 of 5: Parse_Value
define internal void @parse_value_s11992.rec1(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) alwaysinline {
entry:
  %depth_s11993 = alloca i32
  %closing_s11995 = alloca i8, align 2
  %previous_s11996 = alloca i32
  %child_s11997 = alloca i32
  %key_s11998 = alloca [8 x i8], align 8  ; record type
  %t60 = alloca i32  ; copy-in/copy-out temp
  %t116 = alloca [8 x i8]  ; record aggregate
  %t154 = alloca i32  ; copy-in/copy-out temp
  %t292 = alloca i32  ; copy-in/copy-out temp
  %t340 = alloca i32  ; copy-in/copy-out temp
  %t353 = alloca i32  ; copy-in/copy-out temp
  %t366 = alloca i32  ; copy-in/copy-out temp
  %t375 = alloca i32  ; copy-in/copy-out temp
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i32 %p0, ptr %depth_s11993
  %item_s11994 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:371:10]
  ; VAR Closing : i8
  ; [sparrow-json.adb:372:10]
  ; VAR Previous : i32
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %previous_s11996
  ; [sparrow-json.adb:373:10]
  ; VAR Child : i32
  ; [sparrow-json.adb:374:10]
  ; VAR Key : ptr
  %t7 = getelementptr i8, ptr %key_s11998, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 8, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %key_s11998, i64 0
  %t9 = add i32 0, 1
  %t12 = icmp sge i32 %t9, 1
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L51, label %L50, !prof !1
L50:
  br label %L52
L52:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L51:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; First default
  store i32 %t9, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L54, label %L53, !prof !1
L53:
  br label %L52  ; bound check
L54:
  %t23 = getelementptr i8, ptr %t8, i64 4  ; Last default
  store i32 %t17, ptr %t23
  ; [sparrow-json.adb:376:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11994  ; assignment
  ; [sparrow-json.adb:377:10]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:378:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load i8, ptr %__frame.failed_s11955
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_check58
Lorelse_check58:
  br i1 %t27, label %Lorelse_done57, label %Lorelse_right56
Lorelse_right56:
  %t28 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge59
Lorelse_merge59:
  br label %Lorelse_done57
Lorelse_done57:
  %t30 = phi i1 [ true, %Lorelse_check58 ], [ %t29, %Lorelse_merge59 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-json.adb:379:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:380:13]
  ; RETURN from Parse_Value
  ret void
L61:
  br label %L55
  ; -- END IF
L55:
  ; [sparrow-json.adb:383:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t35 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 7 alternative(s): 17 switch entry(s), 0 range compare(s)
  switch i8 %t35, label %L69 [ i8 123, label %L63 i8 91, label %L63 i8 34, label %L64 i8 116, label %L65 i8 102, label %L66 i8 110, label %L67 i8 45, label %L68 i8 48, label %L68 i8 49, label %L68 i8 50, label %L68 i8 51, label %L68 i8 52, label %L68 i8 53, label %L68 i8 54, label %L68 i8 55, label %L68 i8 56, label %L68 i8 57, label %L68 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L63)
L63:
  ; [sparrow-json.adb:385:16]
  ; ASSIGN Closing :=
  ; [sparrow-json.adb:385:28]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t36 = call i8 @current_s11957(ptr %__parent_frame)
  %t37 = add i8 0, 123
  %t38 = icmp eq i8 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L71, label %L72  ; IF expression condition
L71:
  %t41 = add i8 0, 125
  br label %L73
L73:
  br label %L70
L72:
  %t42 = add i8 0, 93
  br label %L74
L74:
  br label %L70
L70:
  %t43 = phi i8 [ %t41, %L73 ], [ %t42, %L74 ]
  %t47 = zext i8 %t43 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 255
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L76, label %L75, !prof !1
L75:
  br label %L52  ; bound check
L76:
  store i8 %t43, ptr %closing_s11995  ; assignment
  ; [sparrow-json.adb:386:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  ; [sparrow-json.adb:386:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t51 = load i8, ptr %closing_s11995
  %t52 = add i8 0, 125
  %t53 = icmp eq i8 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L78, label %L79  ; IF expression condition
L78:
  br label %L80
L80:
  br label %L77
L79:
  br label %L81
L81:
  br label %L77
L77:
  %t58 = phi i8 [ 6, %L80 ], [ 5, %L81 ]
  %t61 = load i32, ptr %item_s11994
  store i32 %t61, ptr %t60  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 %t58, ptr %t60)
  %t62 = load i32, ptr %t60  ; copy-out
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 1048576
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L83, label %L82, !prof !1
L82:
  br label %L52  ; bound check
L83:
  store i32 %t62, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:387:16]
  ; IF statement
  ; -- evaluate condition
  %t68 = load i8, ptr %__frame.failed_s11955
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L85, label %L86  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L85:
  ; [sparrow-json.adb:388:19]
  ; RETURN from Parse_Value
  ret void
L86:
  br label %L84
  ; -- END IF
L84:
  ; [sparrow-json.adb:391:16]
  ; ASSIGN Next :=
  %t70 = load i32, ptr %__frame.next_s11954
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L87, label %L88, !prof !0
L87:
  br label %L52  ; arithmetic overflow
L88:
  %t79 = icmp sge i32 %t74, 1
  %t80 = icmp sle i32 %t74, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L90, label %L89, !prof !1
L89:
  br label %L52  ; bound check
L90:
  store i32 %t74, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:392:16]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:393:16]
  ; IF statement
  ; -- evaluate condition
  %t82 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t84 = icmp ne i8 %t82, 0
  %t85 = xor i1 %t84, 1
  %t83 = zext i1 %t85 to i8
  %t86 = icmp ne i8 %t83, 0
  br label %Landthen_check94
Landthen_check94:
  br i1 %t86, label %Landthen_right92, label %Landthen_done93
Landthen_right92:
  %t87 = call i8 @current_s11957(ptr %__parent_frame)
  %t88 = load i8, ptr %closing_s11995
  %t89 = icmp eq i8 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br label %Landthen_merge95
Landthen_merge95:
  br label %Landthen_done93
Landthen_done93:
  %t92 = phi i1 [ false, %Landthen_check94 ], [ %t91, %Landthen_merge95 ]
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L96, label %L97  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L96:
  ; [sparrow-json.adb:394:19]
  ; ASSIGN Next :=
  %t95 = load i32, ptr %__frame.next_s11954
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L98, label %L99, !prof !0
L98:
  br label %L52  ; arithmetic overflow
L99:
  %t104 = icmp sge i32 %t99, 1
  %t105 = icmp sle i32 %t99, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L101, label %L100, !prof !1
L100:
  br label %L52  ; bound check
L101:
  store i32 %t99, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:395:19]
  ; RETURN from Parse_Value
  ret void
L97:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-json.adb:398:16]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
  ; -- loop header (L102)
L102:
  br label %L103
  ; -- loop body (L103)
L103:
  ; [sparrow-json.adb:399:19]
  ; IF statement
  ; -- evaluate condition
  %t108 = load i32, ptr %depth_s11993, !range !9
  %t110 = icmp eq i32 %t108, 64
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-json.adb:400:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:401:22]
  ; RETURN from Parse_Value
  ret void
L107:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-json.adb:404:19]
  ; ASSIGN Key :=
  %t117 = getelementptr i8, ptr %t116, i64 0  ; field
  %t118 = add i32 0, 1
  %t121 = icmp sge i32 %t118, 1
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L109, label %L108, !prof !1
L108:
  br label %L52  ; bound check
L109:
  store i32 %t118, ptr %t117
  %t124 = getelementptr i8, ptr %t116, i64 4  ; field
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L111, label %L110, !prof !1
L110:
  br label %L52  ; bound check
L111:
  store i32 %t125, ptr %t124
  call void @llvm.memmove.p0.p0.i64(ptr %key_s11998, ptr %t116, i64 8, i1 false)
  ; [sparrow-json.adb:405:19]
  ; IF statement
  ; -- evaluate condition
  %t132 = load i8, ptr %closing_s11995
  %t133 = add i8 0, 125
  %t134 = icmp eq i8 %t132, %t133
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L113, label %L114  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L113:
  ; [sparrow-json.adb:406:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:407:22]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:408:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:409:22]
  ; CALL Expect
  ; apply Expect (procedure)
  %t138 = add i8 0, 58
  %t141 = zext i8 %t138 to i32
  %t142 = icmp sge i32 %t141, 0
  %t143 = icmp sle i32 %t141, 255
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L116, label %L115, !prof !1
L115:
  br label %L52  ; bound check
L116:
  call void @expect_s11959(ptr %__parent_frame, i8 %t138)
  ; [sparrow-json.adb:410:22]
  ; IF statement
  ; -- evaluate condition
  %t145 = load i8, ptr %__frame.failed_s11955
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-json.adb:411:25]
  ; RETURN from Parse_Value
  ret void
L119:
  br label %L117
  ; -- END IF
L117:
  br label %L112
L114:
  br label %L112
  ; -- END IF
L112:
  ; [sparrow-json.adb:415:19]
  ; CALL Parse_Value
  ; apply Parse_Value (procedure)
  %t147 = load i32, ptr %depth_s11993, !range !9
  %t148 = add i32 0, 1
  %t150 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t147, i32 %t148)
  %t151 = extractvalue {i32, i1} %t150, 0
  %t152 = extractvalue {i32, i1} %t150, 1
  br i1 %t152, label %L120, label %L121, !prof !0
L120:
  br label %L52  ; arithmetic overflow
L121:
  %t155 = load i32, ptr %child_s11997
  store i32 %t155, ptr %t154  ; copy-in
  call void @parse_value_s11992.rec2(ptr %__parent_frame, i32 %t151, ptr %t154)
  %t156 = load i32, ptr %t154  ; copy-out
  %t159 = icmp sge i32 %t156, 0
  %t160 = icmp sle i32 %t156, 1048576
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L123, label %L122, !prof !1
L122:
  br label %L52  ; bound check
L123:
  store i32 %t156, ptr %child_s11997  ; OUT param copy-back
  ; [sparrow-json.adb:416:19]
  ; IF statement
  ; -- evaluate condition
  %t162 = load i8, ptr %__frame.failed_s11955
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-json.adb:417:22]
  ; RETURN from Parse_Value
  ret void
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-json.adb:420:19]
  ; ASSIGN .Key :=
  %t165 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t166 = load {ptr, ptr}, ptr %t165  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t166, 0
  %a.bounds = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t173 = icmp eq ptr %a.data, null
  br i1 %t173, label %L127, label %L128, !prof !0
L127:
  br label %L52  ; access check (null dereference)
L128:
  %t174 = load i32, ptr %child_s11997
  %a.last = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first to i64
  %t177 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L129, label %L130, !prof !0
L129:
  br label %L52  ; index check failed
L130:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t188 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t188, ptr %key_s11998, i64 8, i1 false)
  ; [sparrow-json.adb:421:19]
  ; IF statement
  ; -- evaluate condition
  %t191 = load i32, ptr %previous_s11996, !range !7
  %t193 = icmp eq i32 %t191, 0
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-json.adb:422:22]
  ; ASSIGN .First_Child :=
  %t197 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t198 = load {ptr, ptr}, ptr %t197  ; .Nodes
  %a.data.199 = extractvalue {ptr, ptr} %t198, 0
  %a.bounds.200 = extractvalue {ptr, ptr} %t198, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.200, i32 1
  %a1.last.204 = load i32, ptr %a1.last.addr.203
  %t205 = icmp eq ptr %a.data.199, null
  br i1 %t205, label %L134, label %L135, !prof !0
L134:
  br label %L52  ; access check (null dereference)
L135:
  %t206 = load i32, ptr %item_s11994
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.202 to i64
  %t209 = sext i32 %a1.last.204 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L136, label %L137, !prof !0
L136:
  br label %L52  ; index check failed
L137:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.202 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds [25 x i8], ptr %a.data.199, i64 %elt.offset.218  ; &A (I) (composite component)
  %t220 = getelementptr i8, ptr %a.elt.addr.219, i64 17  ; field
  %t221 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t221, ptr %t220  ; assignment
  br label %L131
L133:
  ; -- ELSE branch
  ; [sparrow-json.adb:424:22]
  ; ASSIGN .Next_Sibling :=
  %t223 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t224 = load {ptr, ptr}, ptr %t223  ; .Nodes
  %a.data.225 = extractvalue {ptr, ptr} %t224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp eq ptr %a.data.225, null
  br i1 %t231, label %L138, label %L139, !prof !0
L138:
  br label %L52  ; access check (null dereference)
L139:
  %t232 = load i32, ptr %previous_s11996, !range !7
  %a.last.233 = sext i32 %t232 to i64
  %t234 = sext i32 %a1.first.228 to i64
  %t235 = sext i32 %a1.last.230 to i64
  %index.offset.236 = sub i64 %a.last.233, %t234  ; index - first
  %t237 = sub i64 %t235, %t234
  %t238 = add i64 %t237, 1
  %t239 = icmp slt i64 %t238, 1
  %index.room.240 = select i1 %t239, i64 0, i64 %t238  ; the elements
  %index.outside.241 = icmp uge i64 %index.offset.236, %index.room.240
  br i1 %index.outside.241, label %L140, label %L141, !prof !0
L140:
  br label %L52  ; index check failed
L141:
  %t242 = sext i32 %t232 to i64
  %t243 = sext i32 %a1.first.228 to i64
  %elt.offset.244 = sub nsw i64 %t242, %t243  ; index - A'FIRST
  %a.elt.addr.245 = getelementptr inbounds [25 x i8], ptr %a.data.225, i64 %elt.offset.244  ; &A (I) (composite component)
  %t246 = getelementptr i8, ptr %a.elt.addr.245, i64 21  ; field
  %t247 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t247, ptr %t246  ; assignment
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-json.adb:426:19]
  ; ASSIGN Previous :=
  %t248 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t248, ptr %previous_s11996  ; assignment
  ; [sparrow-json.adb:428:19]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:429:19]
  ; IF statement
  ; -- evaluate condition
  %t250 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L143, label %L144  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L143:
  ; [sparrow-json.adb:430:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:431:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:432:19]
L144:
  %t254 = call i8 @current_s11957(ptr %__parent_frame)
  %t255 = load i8, ptr %closing_s11995
  %t256 = icmp eq i8 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L145, label %L146  ; ELSIF cond
L145:
  ; [sparrow-json.adb:433:22]
  ; ASSIGN Next :=
  %t259 = load i32, ptr %__frame.next_s11954
  %t260 = add i32 0, 1
  %t262 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t259, i32 %t260)
  %t263 = extractvalue {i32, i1} %t262, 0
  %t264 = extractvalue {i32, i1} %t262, 1
  br i1 %t264, label %L147, label %L148, !prof !0
L147:
  br label %L52  ; arithmetic overflow
L148:
  %t268 = icmp sge i32 %t263, 1
  %t269 = icmp sle i32 %t263, 2147483647
  %t270 = and i1 %t268, %t269
  br i1 %t270, label %L150, label %L149, !prof !1
L149:
  br label %L52  ; bound check
L150:
  store i32 %t263, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:434:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #2
  ; [sparrow-json.adb:435:19]
L146:
  %t271 = call i8 @current_s11957(ptr %__parent_frame)
  %t272 = add i8 0, 44
  %t273 = icmp ne i8 %t271, %t272
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L151, label %L152  ; ELSIF cond
L151:
  ; [sparrow-json.adb:436:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:437:22]
  ; RETURN from Parse_Value
  ret void
L152:
  br label %L142
  ; -- END IF
L142:
  ; [sparrow-json.adb:440:19]
  ; ASSIGN Next :=
  %t278 = load i32, ptr %__frame.next_s11954
  %t279 = add i32 0, 1
  %t281 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L153, label %L154, !prof !0
L153:
  br label %L52  ; arithmetic overflow
L154:
  %t287 = icmp sge i32 %t282, 1
  %t288 = icmp sle i32 %t282, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L156, label %L155, !prof !1
L155:
  br label %L52  ; bound check
L156:
  store i32 %t282, ptr %__frame.next_s11954  ; assignment
  ; -- back to loop header
  br label %L102
  ; -- END LOOP (L104)
L104:
  br label %L62
  ; -- alternative #2 body (L64)
L64:
  ; [sparrow-json.adb:443:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t293 = load i32, ptr %item_s11994
  store i32 %t293, ptr %t292  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 4, ptr %t292)
  %t294 = load i32, ptr %t292  ; copy-out
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 1048576
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L158, label %L157, !prof !1
L157:
  br label %L52  ; bound check
L158:
  store i32 %t294, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:444:16]
  ; IF statement
  ; -- evaluate condition
  %t300 = load i8, ptr %__frame.failed_s11955
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-json.adb:445:19]
  ; RETURN from Parse_Value
  ret void
L161:
  br label %L159
  ; -- END IF
L159:
  ; [sparrow-json.adb:447:16]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:448:16]
  ; IF statement
  ; -- evaluate condition
  %t303 = load i8, ptr %__frame.failed_s11955
  %t305 = icmp ne i8 %t303, 0
  %t306 = xor i1 %t305, 1
  %t304 = zext i1 %t306 to i8
  %t307 = icmp ne i8 %t304, 0
  br i1 %t307, label %L163, label %L164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L163:
  ; [sparrow-json.adb:449:19]
  ; ASSIGN .Value :=
  %t309 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t310 = load {ptr, ptr}, ptr %t309  ; .Nodes
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = icmp eq ptr %a.data.311, null
  br i1 %t317, label %L165, label %L166, !prof !0
L165:
  br label %L52  ; access check (null dereference)
L166:
  %t318 = load i32, ptr %item_s11994
  %a.last.319 = sext i32 %t318 to i64
  %t320 = sext i32 %a1.first.314 to i64
  %t321 = sext i32 %a1.last.316 to i64
  %index.offset.322 = sub i64 %a.last.319, %t320  ; index - first
  %t323 = sub i64 %t321, %t320
  %t324 = add i64 %t323, 1
  %t325 = icmp slt i64 %t324, 1
  %index.room.326 = select i1 %t325, i64 0, i64 %t324  ; the elements
  %index.outside.327 = icmp uge i64 %index.offset.322, %index.room.326
  br i1 %index.outside.327, label %L167, label %L168, !prof !0
L167:
  br label %L52  ; index check failed
L168:
  %t328 = sext i32 %t318 to i64
  %t329 = sext i32 %a1.first.314 to i64
  %elt.offset.330 = sub nsw i64 %t328, %t329  ; index - A'FIRST
  %a.elt.addr.331 = getelementptr inbounds [25 x i8], ptr %a.data.311, i64 %elt.offset.330  ; &A (I) (composite component)
  %t332 = getelementptr i8, ptr %a.elt.addr.331, i64 9  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t332, ptr %key_s11998, i64 8, i1 false)
  br label %L162
L164:
  br label %L162
  ; -- END IF
L162:
  br label %L62
  ; -- alternative #3 body (L65)
L65:
  ; [sparrow-json.adb:452:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t335 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t341 = load i32, ptr %item_s11994
  store i32 %t341, ptr %t340  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat, i8 1, ptr %t340)
  %t342 = load i32, ptr %t340  ; copy-out
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 1048576
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L170, label %L169, !prof !1
L169:
  br label %L52  ; bound check
L170:
  store i32 %t342, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #4 body (L66)
L66:
  ; [sparrow-json.adb:454:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t348 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %t348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr @.bnd2, 1
  %t354 = load i32, ptr %item_s11994
  store i32 %t354, ptr %t353  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.350, i8 2, ptr %t353)
  %t355 = load i32, ptr %t353  ; copy-out
  %t358 = icmp sge i32 %t355, 0
  %t359 = icmp sle i32 %t355, 1048576
  %t360 = and i1 %t358, %t359
  br i1 %t360, label %L172, label %L171, !prof !1
L171:
  br label %L52  ; bound check
L172:
  store i32 %t355, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #5 body (L67)
L67:
  ; [sparrow-json.adb:456:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t361 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.362 = insertvalue {ptr, ptr} undef, ptr %t361, 0
  %fat.363 = insertvalue {ptr, ptr} %fat.data.362, ptr @.bnd3, 1
  %t367 = load i32, ptr %item_s11994
  store i32 %t367, ptr %t366  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.363, i8 0, ptr %t366)
  %t368 = load i32, ptr %t366  ; copy-out
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 1048576
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L174, label %L173, !prof !1
L173:
  br label %L52  ; bound check
L174:
  store i32 %t368, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #6 body (L68)
L68:
  ; [sparrow-json.adb:458:16]
  ; CALL Parse_Number
  ; apply Parse_Number (procedure)
  %t376 = load i32, ptr %item_s11994
  store i32 %t376, ptr %t375  ; copy-in
  call void @parse_number_s11987(ptr %__parent_frame, ptr %t375)
  %t377 = load i32, ptr %t375  ; copy-out
  %t380 = icmp sge i32 %t377, 0
  %t381 = icmp sle i32 %t377, 1048576
  %t382 = and i1 %t380, %t381
  br i1 %t382, label %L176, label %L175, !prof !1
L175:
  br label %L52  ; bound check
L176:
  store i32 %t377, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #7 body (L69)
L69:
  ; [sparrow-json.adb:460:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L62
  ; -- END CASE (L62)
L62:
  ret void
}


; recursion copy 2 of 5: Parse_Value
define internal void @parse_value_s11992.rec2(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) alwaysinline {
entry:
  %depth_s11993 = alloca i32
  %closing_s11995 = alloca i8, align 2
  %previous_s11996 = alloca i32
  %child_s11997 = alloca i32
  %key_s11998 = alloca [8 x i8], align 8  ; record type
  %t60 = alloca i32  ; copy-in/copy-out temp
  %t116 = alloca [8 x i8]  ; record aggregate
  %t154 = alloca i32  ; copy-in/copy-out temp
  %t292 = alloca i32  ; copy-in/copy-out temp
  %t340 = alloca i32  ; copy-in/copy-out temp
  %t353 = alloca i32  ; copy-in/copy-out temp
  %t366 = alloca i32  ; copy-in/copy-out temp
  %t375 = alloca i32  ; copy-in/copy-out temp
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i32 %p0, ptr %depth_s11993
  %item_s11994 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:371:10]
  ; VAR Closing : i8
  ; [sparrow-json.adb:372:10]
  ; VAR Previous : i32
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %previous_s11996
  ; [sparrow-json.adb:373:10]
  ; VAR Child : i32
  ; [sparrow-json.adb:374:10]
  ; VAR Key : ptr
  %t7 = getelementptr i8, ptr %key_s11998, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 8, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %key_s11998, i64 0
  %t9 = add i32 0, 1
  %t12 = icmp sge i32 %t9, 1
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L51, label %L50, !prof !1
L50:
  br label %L52
L52:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L51:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; First default
  store i32 %t9, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L54, label %L53, !prof !1
L53:
  br label %L52  ; bound check
L54:
  %t23 = getelementptr i8, ptr %t8, i64 4  ; Last default
  store i32 %t17, ptr %t23
  ; [sparrow-json.adb:376:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11994  ; assignment
  ; [sparrow-json.adb:377:10]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:378:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load i8, ptr %__frame.failed_s11955
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_check58
Lorelse_check58:
  br i1 %t27, label %Lorelse_done57, label %Lorelse_right56
Lorelse_right56:
  %t28 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge59
Lorelse_merge59:
  br label %Lorelse_done57
Lorelse_done57:
  %t30 = phi i1 [ true, %Lorelse_check58 ], [ %t29, %Lorelse_merge59 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-json.adb:379:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:380:13]
  ; RETURN from Parse_Value
  ret void
L61:
  br label %L55
  ; -- END IF
L55:
  ; [sparrow-json.adb:383:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t35 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 7 alternative(s): 17 switch entry(s), 0 range compare(s)
  switch i8 %t35, label %L69 [ i8 123, label %L63 i8 91, label %L63 i8 34, label %L64 i8 116, label %L65 i8 102, label %L66 i8 110, label %L67 i8 45, label %L68 i8 48, label %L68 i8 49, label %L68 i8 50, label %L68 i8 51, label %L68 i8 52, label %L68 i8 53, label %L68 i8 54, label %L68 i8 55, label %L68 i8 56, label %L68 i8 57, label %L68 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L63)
L63:
  ; [sparrow-json.adb:385:16]
  ; ASSIGN Closing :=
  ; [sparrow-json.adb:385:28]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t36 = call i8 @current_s11957(ptr %__parent_frame)
  %t37 = add i8 0, 123
  %t38 = icmp eq i8 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L71, label %L72  ; IF expression condition
L71:
  %t41 = add i8 0, 125
  br label %L73
L73:
  br label %L70
L72:
  %t42 = add i8 0, 93
  br label %L74
L74:
  br label %L70
L70:
  %t43 = phi i8 [ %t41, %L73 ], [ %t42, %L74 ]
  %t47 = zext i8 %t43 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 255
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L76, label %L75, !prof !1
L75:
  br label %L52  ; bound check
L76:
  store i8 %t43, ptr %closing_s11995  ; assignment
  ; [sparrow-json.adb:386:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  ; [sparrow-json.adb:386:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t51 = load i8, ptr %closing_s11995
  %t52 = add i8 0, 125
  %t53 = icmp eq i8 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L78, label %L79  ; IF expression condition
L78:
  br label %L80
L80:
  br label %L77
L79:
  br label %L81
L81:
  br label %L77
L77:
  %t58 = phi i8 [ 6, %L80 ], [ 5, %L81 ]
  %t61 = load i32, ptr %item_s11994
  store i32 %t61, ptr %t60  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 %t58, ptr %t60)
  %t62 = load i32, ptr %t60  ; copy-out
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 1048576
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L83, label %L82, !prof !1
L82:
  br label %L52  ; bound check
L83:
  store i32 %t62, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:387:16]
  ; IF statement
  ; -- evaluate condition
  %t68 = load i8, ptr %__frame.failed_s11955
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L85, label %L86  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L85:
  ; [sparrow-json.adb:388:19]
  ; RETURN from Parse_Value
  ret void
L86:
  br label %L84
  ; -- END IF
L84:
  ; [sparrow-json.adb:391:16]
  ; ASSIGN Next :=
  %t70 = load i32, ptr %__frame.next_s11954
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L87, label %L88, !prof !0
L87:
  br label %L52  ; arithmetic overflow
L88:
  %t79 = icmp sge i32 %t74, 1
  %t80 = icmp sle i32 %t74, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L90, label %L89, !prof !1
L89:
  br label %L52  ; bound check
L90:
  store i32 %t74, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:392:16]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:393:16]
  ; IF statement
  ; -- evaluate condition
  %t82 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t84 = icmp ne i8 %t82, 0
  %t85 = xor i1 %t84, 1
  %t83 = zext i1 %t85 to i8
  %t86 = icmp ne i8 %t83, 0
  br label %Landthen_check94
Landthen_check94:
  br i1 %t86, label %Landthen_right92, label %Landthen_done93
Landthen_right92:
  %t87 = call i8 @current_s11957(ptr %__parent_frame)
  %t88 = load i8, ptr %closing_s11995
  %t89 = icmp eq i8 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br label %Landthen_merge95
Landthen_merge95:
  br label %Landthen_done93
Landthen_done93:
  %t92 = phi i1 [ false, %Landthen_check94 ], [ %t91, %Landthen_merge95 ]
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L96, label %L97  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L96:
  ; [sparrow-json.adb:394:19]
  ; ASSIGN Next :=
  %t95 = load i32, ptr %__frame.next_s11954
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L98, label %L99, !prof !0
L98:
  br label %L52  ; arithmetic overflow
L99:
  %t104 = icmp sge i32 %t99, 1
  %t105 = icmp sle i32 %t99, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L101, label %L100, !prof !1
L100:
  br label %L52  ; bound check
L101:
  store i32 %t99, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:395:19]
  ; RETURN from Parse_Value
  ret void
L97:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-json.adb:398:16]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
  ; -- loop header (L102)
L102:
  br label %L103
  ; -- loop body (L103)
L103:
  ; [sparrow-json.adb:399:19]
  ; IF statement
  ; -- evaluate condition
  %t108 = load i32, ptr %depth_s11993, !range !9
  %t110 = icmp eq i32 %t108, 64
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-json.adb:400:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:401:22]
  ; RETURN from Parse_Value
  ret void
L107:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-json.adb:404:19]
  ; ASSIGN Key :=
  %t117 = getelementptr i8, ptr %t116, i64 0  ; field
  %t118 = add i32 0, 1
  %t121 = icmp sge i32 %t118, 1
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L109, label %L108, !prof !1
L108:
  br label %L52  ; bound check
L109:
  store i32 %t118, ptr %t117
  %t124 = getelementptr i8, ptr %t116, i64 4  ; field
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L111, label %L110, !prof !1
L110:
  br label %L52  ; bound check
L111:
  store i32 %t125, ptr %t124
  call void @llvm.memmove.p0.p0.i64(ptr %key_s11998, ptr %t116, i64 8, i1 false)
  ; [sparrow-json.adb:405:19]
  ; IF statement
  ; -- evaluate condition
  %t132 = load i8, ptr %closing_s11995
  %t133 = add i8 0, 125
  %t134 = icmp eq i8 %t132, %t133
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L113, label %L114  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L113:
  ; [sparrow-json.adb:406:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:407:22]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:408:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:409:22]
  ; CALL Expect
  ; apply Expect (procedure)
  %t138 = add i8 0, 58
  %t141 = zext i8 %t138 to i32
  %t142 = icmp sge i32 %t141, 0
  %t143 = icmp sle i32 %t141, 255
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L116, label %L115, !prof !1
L115:
  br label %L52  ; bound check
L116:
  call void @expect_s11959(ptr %__parent_frame, i8 %t138)
  ; [sparrow-json.adb:410:22]
  ; IF statement
  ; -- evaluate condition
  %t145 = load i8, ptr %__frame.failed_s11955
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-json.adb:411:25]
  ; RETURN from Parse_Value
  ret void
L119:
  br label %L117
  ; -- END IF
L117:
  br label %L112
L114:
  br label %L112
  ; -- END IF
L112:
  ; [sparrow-json.adb:415:19]
  ; CALL Parse_Value
  ; apply Parse_Value (procedure)
  %t147 = load i32, ptr %depth_s11993, !range !9
  %t148 = add i32 0, 1
  %t150 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t147, i32 %t148)
  %t151 = extractvalue {i32, i1} %t150, 0
  %t152 = extractvalue {i32, i1} %t150, 1
  br i1 %t152, label %L120, label %L121, !prof !0
L120:
  br label %L52  ; arithmetic overflow
L121:
  %t155 = load i32, ptr %child_s11997
  store i32 %t155, ptr %t154  ; copy-in
  call void @parse_value_s11992.rec3(ptr %__parent_frame, i32 %t151, ptr %t154)
  %t156 = load i32, ptr %t154  ; copy-out
  %t159 = icmp sge i32 %t156, 0
  %t160 = icmp sle i32 %t156, 1048576
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L123, label %L122, !prof !1
L122:
  br label %L52  ; bound check
L123:
  store i32 %t156, ptr %child_s11997  ; OUT param copy-back
  ; [sparrow-json.adb:416:19]
  ; IF statement
  ; -- evaluate condition
  %t162 = load i8, ptr %__frame.failed_s11955
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-json.adb:417:22]
  ; RETURN from Parse_Value
  ret void
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-json.adb:420:19]
  ; ASSIGN .Key :=
  %t165 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t166 = load {ptr, ptr}, ptr %t165  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t166, 0
  %a.bounds = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t173 = icmp eq ptr %a.data, null
  br i1 %t173, label %L127, label %L128, !prof !0
L127:
  br label %L52  ; access check (null dereference)
L128:
  %t174 = load i32, ptr %child_s11997
  %a.last = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first to i64
  %t177 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L129, label %L130, !prof !0
L129:
  br label %L52  ; index check failed
L130:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t188 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t188, ptr %key_s11998, i64 8, i1 false)
  ; [sparrow-json.adb:421:19]
  ; IF statement
  ; -- evaluate condition
  %t191 = load i32, ptr %previous_s11996, !range !7
  %t193 = icmp eq i32 %t191, 0
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-json.adb:422:22]
  ; ASSIGN .First_Child :=
  %t197 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t198 = load {ptr, ptr}, ptr %t197  ; .Nodes
  %a.data.199 = extractvalue {ptr, ptr} %t198, 0
  %a.bounds.200 = extractvalue {ptr, ptr} %t198, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.200, i32 1
  %a1.last.204 = load i32, ptr %a1.last.addr.203
  %t205 = icmp eq ptr %a.data.199, null
  br i1 %t205, label %L134, label %L135, !prof !0
L134:
  br label %L52  ; access check (null dereference)
L135:
  %t206 = load i32, ptr %item_s11994
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.202 to i64
  %t209 = sext i32 %a1.last.204 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L136, label %L137, !prof !0
L136:
  br label %L52  ; index check failed
L137:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.202 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds [25 x i8], ptr %a.data.199, i64 %elt.offset.218  ; &A (I) (composite component)
  %t220 = getelementptr i8, ptr %a.elt.addr.219, i64 17  ; field
  %t221 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t221, ptr %t220  ; assignment
  br label %L131
L133:
  ; -- ELSE branch
  ; [sparrow-json.adb:424:22]
  ; ASSIGN .Next_Sibling :=
  %t223 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t224 = load {ptr, ptr}, ptr %t223  ; .Nodes
  %a.data.225 = extractvalue {ptr, ptr} %t224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp eq ptr %a.data.225, null
  br i1 %t231, label %L138, label %L139, !prof !0
L138:
  br label %L52  ; access check (null dereference)
L139:
  %t232 = load i32, ptr %previous_s11996, !range !7
  %a.last.233 = sext i32 %t232 to i64
  %t234 = sext i32 %a1.first.228 to i64
  %t235 = sext i32 %a1.last.230 to i64
  %index.offset.236 = sub i64 %a.last.233, %t234  ; index - first
  %t237 = sub i64 %t235, %t234
  %t238 = add i64 %t237, 1
  %t239 = icmp slt i64 %t238, 1
  %index.room.240 = select i1 %t239, i64 0, i64 %t238  ; the elements
  %index.outside.241 = icmp uge i64 %index.offset.236, %index.room.240
  br i1 %index.outside.241, label %L140, label %L141, !prof !0
L140:
  br label %L52  ; index check failed
L141:
  %t242 = sext i32 %t232 to i64
  %t243 = sext i32 %a1.first.228 to i64
  %elt.offset.244 = sub nsw i64 %t242, %t243  ; index - A'FIRST
  %a.elt.addr.245 = getelementptr inbounds [25 x i8], ptr %a.data.225, i64 %elt.offset.244  ; &A (I) (composite component)
  %t246 = getelementptr i8, ptr %a.elt.addr.245, i64 21  ; field
  %t247 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t247, ptr %t246  ; assignment
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-json.adb:426:19]
  ; ASSIGN Previous :=
  %t248 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t248, ptr %previous_s11996  ; assignment
  ; [sparrow-json.adb:428:19]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:429:19]
  ; IF statement
  ; -- evaluate condition
  %t250 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L143, label %L144  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L143:
  ; [sparrow-json.adb:430:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:431:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:432:19]
L144:
  %t254 = call i8 @current_s11957(ptr %__parent_frame)
  %t255 = load i8, ptr %closing_s11995
  %t256 = icmp eq i8 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L145, label %L146  ; ELSIF cond
L145:
  ; [sparrow-json.adb:433:22]
  ; ASSIGN Next :=
  %t259 = load i32, ptr %__frame.next_s11954
  %t260 = add i32 0, 1
  %t262 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t259, i32 %t260)
  %t263 = extractvalue {i32, i1} %t262, 0
  %t264 = extractvalue {i32, i1} %t262, 1
  br i1 %t264, label %L147, label %L148, !prof !0
L147:
  br label %L52  ; arithmetic overflow
L148:
  %t268 = icmp sge i32 %t263, 1
  %t269 = icmp sle i32 %t263, 2147483647
  %t270 = and i1 %t268, %t269
  br i1 %t270, label %L150, label %L149, !prof !1
L149:
  br label %L52  ; bound check
L150:
  store i32 %t263, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:434:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #2
  ; [sparrow-json.adb:435:19]
L146:
  %t271 = call i8 @current_s11957(ptr %__parent_frame)
  %t272 = add i8 0, 44
  %t273 = icmp ne i8 %t271, %t272
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L151, label %L152  ; ELSIF cond
L151:
  ; [sparrow-json.adb:436:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:437:22]
  ; RETURN from Parse_Value
  ret void
L152:
  br label %L142
  ; -- END IF
L142:
  ; [sparrow-json.adb:440:19]
  ; ASSIGN Next :=
  %t278 = load i32, ptr %__frame.next_s11954
  %t279 = add i32 0, 1
  %t281 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L153, label %L154, !prof !0
L153:
  br label %L52  ; arithmetic overflow
L154:
  %t287 = icmp sge i32 %t282, 1
  %t288 = icmp sle i32 %t282, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L156, label %L155, !prof !1
L155:
  br label %L52  ; bound check
L156:
  store i32 %t282, ptr %__frame.next_s11954  ; assignment
  ; -- back to loop header
  br label %L102
  ; -- END LOOP (L104)
L104:
  br label %L62
  ; -- alternative #2 body (L64)
L64:
  ; [sparrow-json.adb:443:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t293 = load i32, ptr %item_s11994
  store i32 %t293, ptr %t292  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 4, ptr %t292)
  %t294 = load i32, ptr %t292  ; copy-out
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 1048576
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L158, label %L157, !prof !1
L157:
  br label %L52  ; bound check
L158:
  store i32 %t294, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:444:16]
  ; IF statement
  ; -- evaluate condition
  %t300 = load i8, ptr %__frame.failed_s11955
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-json.adb:445:19]
  ; RETURN from Parse_Value
  ret void
L161:
  br label %L159
  ; -- END IF
L159:
  ; [sparrow-json.adb:447:16]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:448:16]
  ; IF statement
  ; -- evaluate condition
  %t303 = load i8, ptr %__frame.failed_s11955
  %t305 = icmp ne i8 %t303, 0
  %t306 = xor i1 %t305, 1
  %t304 = zext i1 %t306 to i8
  %t307 = icmp ne i8 %t304, 0
  br i1 %t307, label %L163, label %L164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L163:
  ; [sparrow-json.adb:449:19]
  ; ASSIGN .Value :=
  %t309 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t310 = load {ptr, ptr}, ptr %t309  ; .Nodes
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = icmp eq ptr %a.data.311, null
  br i1 %t317, label %L165, label %L166, !prof !0
L165:
  br label %L52  ; access check (null dereference)
L166:
  %t318 = load i32, ptr %item_s11994
  %a.last.319 = sext i32 %t318 to i64
  %t320 = sext i32 %a1.first.314 to i64
  %t321 = sext i32 %a1.last.316 to i64
  %index.offset.322 = sub i64 %a.last.319, %t320  ; index - first
  %t323 = sub i64 %t321, %t320
  %t324 = add i64 %t323, 1
  %t325 = icmp slt i64 %t324, 1
  %index.room.326 = select i1 %t325, i64 0, i64 %t324  ; the elements
  %index.outside.327 = icmp uge i64 %index.offset.322, %index.room.326
  br i1 %index.outside.327, label %L167, label %L168, !prof !0
L167:
  br label %L52  ; index check failed
L168:
  %t328 = sext i32 %t318 to i64
  %t329 = sext i32 %a1.first.314 to i64
  %elt.offset.330 = sub nsw i64 %t328, %t329  ; index - A'FIRST
  %a.elt.addr.331 = getelementptr inbounds [25 x i8], ptr %a.data.311, i64 %elt.offset.330  ; &A (I) (composite component)
  %t332 = getelementptr i8, ptr %a.elt.addr.331, i64 9  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t332, ptr %key_s11998, i64 8, i1 false)
  br label %L162
L164:
  br label %L162
  ; -- END IF
L162:
  br label %L62
  ; -- alternative #3 body (L65)
L65:
  ; [sparrow-json.adb:452:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t335 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t341 = load i32, ptr %item_s11994
  store i32 %t341, ptr %t340  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat, i8 1, ptr %t340)
  %t342 = load i32, ptr %t340  ; copy-out
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 1048576
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L170, label %L169, !prof !1
L169:
  br label %L52  ; bound check
L170:
  store i32 %t342, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #4 body (L66)
L66:
  ; [sparrow-json.adb:454:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t348 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %t348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr @.bnd2, 1
  %t354 = load i32, ptr %item_s11994
  store i32 %t354, ptr %t353  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.350, i8 2, ptr %t353)
  %t355 = load i32, ptr %t353  ; copy-out
  %t358 = icmp sge i32 %t355, 0
  %t359 = icmp sle i32 %t355, 1048576
  %t360 = and i1 %t358, %t359
  br i1 %t360, label %L172, label %L171, !prof !1
L171:
  br label %L52  ; bound check
L172:
  store i32 %t355, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #5 body (L67)
L67:
  ; [sparrow-json.adb:456:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t361 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.362 = insertvalue {ptr, ptr} undef, ptr %t361, 0
  %fat.363 = insertvalue {ptr, ptr} %fat.data.362, ptr @.bnd3, 1
  %t367 = load i32, ptr %item_s11994
  store i32 %t367, ptr %t366  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.363, i8 0, ptr %t366)
  %t368 = load i32, ptr %t366  ; copy-out
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 1048576
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L174, label %L173, !prof !1
L173:
  br label %L52  ; bound check
L174:
  store i32 %t368, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #6 body (L68)
L68:
  ; [sparrow-json.adb:458:16]
  ; CALL Parse_Number
  ; apply Parse_Number (procedure)
  %t376 = load i32, ptr %item_s11994
  store i32 %t376, ptr %t375  ; copy-in
  call void @parse_number_s11987(ptr %__parent_frame, ptr %t375)
  %t377 = load i32, ptr %t375  ; copy-out
  %t380 = icmp sge i32 %t377, 0
  %t381 = icmp sle i32 %t377, 1048576
  %t382 = and i1 %t380, %t381
  br i1 %t382, label %L176, label %L175, !prof !1
L175:
  br label %L52  ; bound check
L176:
  store i32 %t377, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #7 body (L69)
L69:
  ; [sparrow-json.adb:460:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L62
  ; -- END CASE (L62)
L62:
  ret void
}


; recursion copy 3 of 5: Parse_Value
define internal void @parse_value_s11992.rec3(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) alwaysinline {
entry:
  %depth_s11993 = alloca i32
  %closing_s11995 = alloca i8, align 2
  %previous_s11996 = alloca i32
  %child_s11997 = alloca i32
  %key_s11998 = alloca [8 x i8], align 8  ; record type
  %t60 = alloca i32  ; copy-in/copy-out temp
  %t116 = alloca [8 x i8]  ; record aggregate
  %t154 = alloca i32  ; copy-in/copy-out temp
  %t292 = alloca i32  ; copy-in/copy-out temp
  %t340 = alloca i32  ; copy-in/copy-out temp
  %t353 = alloca i32  ; copy-in/copy-out temp
  %t366 = alloca i32  ; copy-in/copy-out temp
  %t375 = alloca i32  ; copy-in/copy-out temp
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i32 %p0, ptr %depth_s11993
  %item_s11994 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:371:10]
  ; VAR Closing : i8
  ; [sparrow-json.adb:372:10]
  ; VAR Previous : i32
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %previous_s11996
  ; [sparrow-json.adb:373:10]
  ; VAR Child : i32
  ; [sparrow-json.adb:374:10]
  ; VAR Key : ptr
  %t7 = getelementptr i8, ptr %key_s11998, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 8, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %key_s11998, i64 0
  %t9 = add i32 0, 1
  %t12 = icmp sge i32 %t9, 1
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L51, label %L50, !prof !1
L50:
  br label %L52
L52:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L51:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; First default
  store i32 %t9, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L54, label %L53, !prof !1
L53:
  br label %L52  ; bound check
L54:
  %t23 = getelementptr i8, ptr %t8, i64 4  ; Last default
  store i32 %t17, ptr %t23
  ; [sparrow-json.adb:376:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11994  ; assignment
  ; [sparrow-json.adb:377:10]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:378:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load i8, ptr %__frame.failed_s11955
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_check58
Lorelse_check58:
  br i1 %t27, label %Lorelse_done57, label %Lorelse_right56
Lorelse_right56:
  %t28 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge59
Lorelse_merge59:
  br label %Lorelse_done57
Lorelse_done57:
  %t30 = phi i1 [ true, %Lorelse_check58 ], [ %t29, %Lorelse_merge59 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-json.adb:379:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:380:13]
  ; RETURN from Parse_Value
  ret void
L61:
  br label %L55
  ; -- END IF
L55:
  ; [sparrow-json.adb:383:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t35 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 7 alternative(s): 17 switch entry(s), 0 range compare(s)
  switch i8 %t35, label %L69 [ i8 123, label %L63 i8 91, label %L63 i8 34, label %L64 i8 116, label %L65 i8 102, label %L66 i8 110, label %L67 i8 45, label %L68 i8 48, label %L68 i8 49, label %L68 i8 50, label %L68 i8 51, label %L68 i8 52, label %L68 i8 53, label %L68 i8 54, label %L68 i8 55, label %L68 i8 56, label %L68 i8 57, label %L68 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L63)
L63:
  ; [sparrow-json.adb:385:16]
  ; ASSIGN Closing :=
  ; [sparrow-json.adb:385:28]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t36 = call i8 @current_s11957(ptr %__parent_frame)
  %t37 = add i8 0, 123
  %t38 = icmp eq i8 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L71, label %L72  ; IF expression condition
L71:
  %t41 = add i8 0, 125
  br label %L73
L73:
  br label %L70
L72:
  %t42 = add i8 0, 93
  br label %L74
L74:
  br label %L70
L70:
  %t43 = phi i8 [ %t41, %L73 ], [ %t42, %L74 ]
  %t47 = zext i8 %t43 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 255
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L76, label %L75, !prof !1
L75:
  br label %L52  ; bound check
L76:
  store i8 %t43, ptr %closing_s11995  ; assignment
  ; [sparrow-json.adb:386:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  ; [sparrow-json.adb:386:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t51 = load i8, ptr %closing_s11995
  %t52 = add i8 0, 125
  %t53 = icmp eq i8 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L78, label %L79  ; IF expression condition
L78:
  br label %L80
L80:
  br label %L77
L79:
  br label %L81
L81:
  br label %L77
L77:
  %t58 = phi i8 [ 6, %L80 ], [ 5, %L81 ]
  %t61 = load i32, ptr %item_s11994
  store i32 %t61, ptr %t60  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 %t58, ptr %t60)
  %t62 = load i32, ptr %t60  ; copy-out
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 1048576
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L83, label %L82, !prof !1
L82:
  br label %L52  ; bound check
L83:
  store i32 %t62, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:387:16]
  ; IF statement
  ; -- evaluate condition
  %t68 = load i8, ptr %__frame.failed_s11955
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L85, label %L86  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L85:
  ; [sparrow-json.adb:388:19]
  ; RETURN from Parse_Value
  ret void
L86:
  br label %L84
  ; -- END IF
L84:
  ; [sparrow-json.adb:391:16]
  ; ASSIGN Next :=
  %t70 = load i32, ptr %__frame.next_s11954
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L87, label %L88, !prof !0
L87:
  br label %L52  ; arithmetic overflow
L88:
  %t79 = icmp sge i32 %t74, 1
  %t80 = icmp sle i32 %t74, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L90, label %L89, !prof !1
L89:
  br label %L52  ; bound check
L90:
  store i32 %t74, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:392:16]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:393:16]
  ; IF statement
  ; -- evaluate condition
  %t82 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t84 = icmp ne i8 %t82, 0
  %t85 = xor i1 %t84, 1
  %t83 = zext i1 %t85 to i8
  %t86 = icmp ne i8 %t83, 0
  br label %Landthen_check94
Landthen_check94:
  br i1 %t86, label %Landthen_right92, label %Landthen_done93
Landthen_right92:
  %t87 = call i8 @current_s11957(ptr %__parent_frame)
  %t88 = load i8, ptr %closing_s11995
  %t89 = icmp eq i8 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br label %Landthen_merge95
Landthen_merge95:
  br label %Landthen_done93
Landthen_done93:
  %t92 = phi i1 [ false, %Landthen_check94 ], [ %t91, %Landthen_merge95 ]
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L96, label %L97  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L96:
  ; [sparrow-json.adb:394:19]
  ; ASSIGN Next :=
  %t95 = load i32, ptr %__frame.next_s11954
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L98, label %L99, !prof !0
L98:
  br label %L52  ; arithmetic overflow
L99:
  %t104 = icmp sge i32 %t99, 1
  %t105 = icmp sle i32 %t99, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L101, label %L100, !prof !1
L100:
  br label %L52  ; bound check
L101:
  store i32 %t99, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:395:19]
  ; RETURN from Parse_Value
  ret void
L97:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-json.adb:398:16]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
  ; -- loop header (L102)
L102:
  br label %L103
  ; -- loop body (L103)
L103:
  ; [sparrow-json.adb:399:19]
  ; IF statement
  ; -- evaluate condition
  %t108 = load i32, ptr %depth_s11993, !range !9
  %t110 = icmp eq i32 %t108, 64
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-json.adb:400:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:401:22]
  ; RETURN from Parse_Value
  ret void
L107:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-json.adb:404:19]
  ; ASSIGN Key :=
  %t117 = getelementptr i8, ptr %t116, i64 0  ; field
  %t118 = add i32 0, 1
  %t121 = icmp sge i32 %t118, 1
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L109, label %L108, !prof !1
L108:
  br label %L52  ; bound check
L109:
  store i32 %t118, ptr %t117
  %t124 = getelementptr i8, ptr %t116, i64 4  ; field
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L111, label %L110, !prof !1
L110:
  br label %L52  ; bound check
L111:
  store i32 %t125, ptr %t124
  call void @llvm.memmove.p0.p0.i64(ptr %key_s11998, ptr %t116, i64 8, i1 false)
  ; [sparrow-json.adb:405:19]
  ; IF statement
  ; -- evaluate condition
  %t132 = load i8, ptr %closing_s11995
  %t133 = add i8 0, 125
  %t134 = icmp eq i8 %t132, %t133
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L113, label %L114  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L113:
  ; [sparrow-json.adb:406:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:407:22]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:408:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:409:22]
  ; CALL Expect
  ; apply Expect (procedure)
  %t138 = add i8 0, 58
  %t141 = zext i8 %t138 to i32
  %t142 = icmp sge i32 %t141, 0
  %t143 = icmp sle i32 %t141, 255
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L116, label %L115, !prof !1
L115:
  br label %L52  ; bound check
L116:
  call void @expect_s11959(ptr %__parent_frame, i8 %t138)
  ; [sparrow-json.adb:410:22]
  ; IF statement
  ; -- evaluate condition
  %t145 = load i8, ptr %__frame.failed_s11955
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-json.adb:411:25]
  ; RETURN from Parse_Value
  ret void
L119:
  br label %L117
  ; -- END IF
L117:
  br label %L112
L114:
  br label %L112
  ; -- END IF
L112:
  ; [sparrow-json.adb:415:19]
  ; CALL Parse_Value
  ; apply Parse_Value (procedure)
  %t147 = load i32, ptr %depth_s11993, !range !9
  %t148 = add i32 0, 1
  %t150 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t147, i32 %t148)
  %t151 = extractvalue {i32, i1} %t150, 0
  %t152 = extractvalue {i32, i1} %t150, 1
  br i1 %t152, label %L120, label %L121, !prof !0
L120:
  br label %L52  ; arithmetic overflow
L121:
  %t155 = load i32, ptr %child_s11997
  store i32 %t155, ptr %t154  ; copy-in
  call void @parse_value_s11992.rec4(ptr %__parent_frame, i32 %t151, ptr %t154)
  %t156 = load i32, ptr %t154  ; copy-out
  %t159 = icmp sge i32 %t156, 0
  %t160 = icmp sle i32 %t156, 1048576
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L123, label %L122, !prof !1
L122:
  br label %L52  ; bound check
L123:
  store i32 %t156, ptr %child_s11997  ; OUT param copy-back
  ; [sparrow-json.adb:416:19]
  ; IF statement
  ; -- evaluate condition
  %t162 = load i8, ptr %__frame.failed_s11955
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-json.adb:417:22]
  ; RETURN from Parse_Value
  ret void
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-json.adb:420:19]
  ; ASSIGN .Key :=
  %t165 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t166 = load {ptr, ptr}, ptr %t165  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t166, 0
  %a.bounds = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t173 = icmp eq ptr %a.data, null
  br i1 %t173, label %L127, label %L128, !prof !0
L127:
  br label %L52  ; access check (null dereference)
L128:
  %t174 = load i32, ptr %child_s11997
  %a.last = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first to i64
  %t177 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L129, label %L130, !prof !0
L129:
  br label %L52  ; index check failed
L130:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t188 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t188, ptr %key_s11998, i64 8, i1 false)
  ; [sparrow-json.adb:421:19]
  ; IF statement
  ; -- evaluate condition
  %t191 = load i32, ptr %previous_s11996, !range !7
  %t193 = icmp eq i32 %t191, 0
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-json.adb:422:22]
  ; ASSIGN .First_Child :=
  %t197 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t198 = load {ptr, ptr}, ptr %t197  ; .Nodes
  %a.data.199 = extractvalue {ptr, ptr} %t198, 0
  %a.bounds.200 = extractvalue {ptr, ptr} %t198, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.200, i32 1
  %a1.last.204 = load i32, ptr %a1.last.addr.203
  %t205 = icmp eq ptr %a.data.199, null
  br i1 %t205, label %L134, label %L135, !prof !0
L134:
  br label %L52  ; access check (null dereference)
L135:
  %t206 = load i32, ptr %item_s11994
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.202 to i64
  %t209 = sext i32 %a1.last.204 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L136, label %L137, !prof !0
L136:
  br label %L52  ; index check failed
L137:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.202 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds [25 x i8], ptr %a.data.199, i64 %elt.offset.218  ; &A (I) (composite component)
  %t220 = getelementptr i8, ptr %a.elt.addr.219, i64 17  ; field
  %t221 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t221, ptr %t220  ; assignment
  br label %L131
L133:
  ; -- ELSE branch
  ; [sparrow-json.adb:424:22]
  ; ASSIGN .Next_Sibling :=
  %t223 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t224 = load {ptr, ptr}, ptr %t223  ; .Nodes
  %a.data.225 = extractvalue {ptr, ptr} %t224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp eq ptr %a.data.225, null
  br i1 %t231, label %L138, label %L139, !prof !0
L138:
  br label %L52  ; access check (null dereference)
L139:
  %t232 = load i32, ptr %previous_s11996, !range !7
  %a.last.233 = sext i32 %t232 to i64
  %t234 = sext i32 %a1.first.228 to i64
  %t235 = sext i32 %a1.last.230 to i64
  %index.offset.236 = sub i64 %a.last.233, %t234  ; index - first
  %t237 = sub i64 %t235, %t234
  %t238 = add i64 %t237, 1
  %t239 = icmp slt i64 %t238, 1
  %index.room.240 = select i1 %t239, i64 0, i64 %t238  ; the elements
  %index.outside.241 = icmp uge i64 %index.offset.236, %index.room.240
  br i1 %index.outside.241, label %L140, label %L141, !prof !0
L140:
  br label %L52  ; index check failed
L141:
  %t242 = sext i32 %t232 to i64
  %t243 = sext i32 %a1.first.228 to i64
  %elt.offset.244 = sub nsw i64 %t242, %t243  ; index - A'FIRST
  %a.elt.addr.245 = getelementptr inbounds [25 x i8], ptr %a.data.225, i64 %elt.offset.244  ; &A (I) (composite component)
  %t246 = getelementptr i8, ptr %a.elt.addr.245, i64 21  ; field
  %t247 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t247, ptr %t246  ; assignment
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-json.adb:426:19]
  ; ASSIGN Previous :=
  %t248 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t248, ptr %previous_s11996  ; assignment
  ; [sparrow-json.adb:428:19]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:429:19]
  ; IF statement
  ; -- evaluate condition
  %t250 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L143, label %L144  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L143:
  ; [sparrow-json.adb:430:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:431:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:432:19]
L144:
  %t254 = call i8 @current_s11957(ptr %__parent_frame)
  %t255 = load i8, ptr %closing_s11995
  %t256 = icmp eq i8 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L145, label %L146  ; ELSIF cond
L145:
  ; [sparrow-json.adb:433:22]
  ; ASSIGN Next :=
  %t259 = load i32, ptr %__frame.next_s11954
  %t260 = add i32 0, 1
  %t262 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t259, i32 %t260)
  %t263 = extractvalue {i32, i1} %t262, 0
  %t264 = extractvalue {i32, i1} %t262, 1
  br i1 %t264, label %L147, label %L148, !prof !0
L147:
  br label %L52  ; arithmetic overflow
L148:
  %t268 = icmp sge i32 %t263, 1
  %t269 = icmp sle i32 %t263, 2147483647
  %t270 = and i1 %t268, %t269
  br i1 %t270, label %L150, label %L149, !prof !1
L149:
  br label %L52  ; bound check
L150:
  store i32 %t263, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:434:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #2
  ; [sparrow-json.adb:435:19]
L146:
  %t271 = call i8 @current_s11957(ptr %__parent_frame)
  %t272 = add i8 0, 44
  %t273 = icmp ne i8 %t271, %t272
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L151, label %L152  ; ELSIF cond
L151:
  ; [sparrow-json.adb:436:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:437:22]
  ; RETURN from Parse_Value
  ret void
L152:
  br label %L142
  ; -- END IF
L142:
  ; [sparrow-json.adb:440:19]
  ; ASSIGN Next :=
  %t278 = load i32, ptr %__frame.next_s11954
  %t279 = add i32 0, 1
  %t281 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L153, label %L154, !prof !0
L153:
  br label %L52  ; arithmetic overflow
L154:
  %t287 = icmp sge i32 %t282, 1
  %t288 = icmp sle i32 %t282, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L156, label %L155, !prof !1
L155:
  br label %L52  ; bound check
L156:
  store i32 %t282, ptr %__frame.next_s11954  ; assignment
  ; -- back to loop header
  br label %L102
  ; -- END LOOP (L104)
L104:
  br label %L62
  ; -- alternative #2 body (L64)
L64:
  ; [sparrow-json.adb:443:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t293 = load i32, ptr %item_s11994
  store i32 %t293, ptr %t292  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 4, ptr %t292)
  %t294 = load i32, ptr %t292  ; copy-out
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 1048576
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L158, label %L157, !prof !1
L157:
  br label %L52  ; bound check
L158:
  store i32 %t294, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:444:16]
  ; IF statement
  ; -- evaluate condition
  %t300 = load i8, ptr %__frame.failed_s11955
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-json.adb:445:19]
  ; RETURN from Parse_Value
  ret void
L161:
  br label %L159
  ; -- END IF
L159:
  ; [sparrow-json.adb:447:16]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:448:16]
  ; IF statement
  ; -- evaluate condition
  %t303 = load i8, ptr %__frame.failed_s11955
  %t305 = icmp ne i8 %t303, 0
  %t306 = xor i1 %t305, 1
  %t304 = zext i1 %t306 to i8
  %t307 = icmp ne i8 %t304, 0
  br i1 %t307, label %L163, label %L164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L163:
  ; [sparrow-json.adb:449:19]
  ; ASSIGN .Value :=
  %t309 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t310 = load {ptr, ptr}, ptr %t309  ; .Nodes
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = icmp eq ptr %a.data.311, null
  br i1 %t317, label %L165, label %L166, !prof !0
L165:
  br label %L52  ; access check (null dereference)
L166:
  %t318 = load i32, ptr %item_s11994
  %a.last.319 = sext i32 %t318 to i64
  %t320 = sext i32 %a1.first.314 to i64
  %t321 = sext i32 %a1.last.316 to i64
  %index.offset.322 = sub i64 %a.last.319, %t320  ; index - first
  %t323 = sub i64 %t321, %t320
  %t324 = add i64 %t323, 1
  %t325 = icmp slt i64 %t324, 1
  %index.room.326 = select i1 %t325, i64 0, i64 %t324  ; the elements
  %index.outside.327 = icmp uge i64 %index.offset.322, %index.room.326
  br i1 %index.outside.327, label %L167, label %L168, !prof !0
L167:
  br label %L52  ; index check failed
L168:
  %t328 = sext i32 %t318 to i64
  %t329 = sext i32 %a1.first.314 to i64
  %elt.offset.330 = sub nsw i64 %t328, %t329  ; index - A'FIRST
  %a.elt.addr.331 = getelementptr inbounds [25 x i8], ptr %a.data.311, i64 %elt.offset.330  ; &A (I) (composite component)
  %t332 = getelementptr i8, ptr %a.elt.addr.331, i64 9  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t332, ptr %key_s11998, i64 8, i1 false)
  br label %L162
L164:
  br label %L162
  ; -- END IF
L162:
  br label %L62
  ; -- alternative #3 body (L65)
L65:
  ; [sparrow-json.adb:452:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t335 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t341 = load i32, ptr %item_s11994
  store i32 %t341, ptr %t340  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat, i8 1, ptr %t340)
  %t342 = load i32, ptr %t340  ; copy-out
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 1048576
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L170, label %L169, !prof !1
L169:
  br label %L52  ; bound check
L170:
  store i32 %t342, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #4 body (L66)
L66:
  ; [sparrow-json.adb:454:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t348 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %t348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr @.bnd2, 1
  %t354 = load i32, ptr %item_s11994
  store i32 %t354, ptr %t353  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.350, i8 2, ptr %t353)
  %t355 = load i32, ptr %t353  ; copy-out
  %t358 = icmp sge i32 %t355, 0
  %t359 = icmp sle i32 %t355, 1048576
  %t360 = and i1 %t358, %t359
  br i1 %t360, label %L172, label %L171, !prof !1
L171:
  br label %L52  ; bound check
L172:
  store i32 %t355, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #5 body (L67)
L67:
  ; [sparrow-json.adb:456:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t361 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.362 = insertvalue {ptr, ptr} undef, ptr %t361, 0
  %fat.363 = insertvalue {ptr, ptr} %fat.data.362, ptr @.bnd3, 1
  %t367 = load i32, ptr %item_s11994
  store i32 %t367, ptr %t366  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.363, i8 0, ptr %t366)
  %t368 = load i32, ptr %t366  ; copy-out
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 1048576
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L174, label %L173, !prof !1
L173:
  br label %L52  ; bound check
L174:
  store i32 %t368, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #6 body (L68)
L68:
  ; [sparrow-json.adb:458:16]
  ; CALL Parse_Number
  ; apply Parse_Number (procedure)
  %t376 = load i32, ptr %item_s11994
  store i32 %t376, ptr %t375  ; copy-in
  call void @parse_number_s11987(ptr %__parent_frame, ptr %t375)
  %t377 = load i32, ptr %t375  ; copy-out
  %t380 = icmp sge i32 %t377, 0
  %t381 = icmp sle i32 %t377, 1048576
  %t382 = and i1 %t380, %t381
  br i1 %t382, label %L176, label %L175, !prof !1
L175:
  br label %L52  ; bound check
L176:
  store i32 %t377, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #7 body (L69)
L69:
  ; [sparrow-json.adb:460:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L62
  ; -- END CASE (L62)
L62:
  ret void
}


; recursion copy 4 of 5: Parse_Value
define internal void @parse_value_s11992.rec4(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) alwaysinline {
entry:
  %depth_s11993 = alloca i32
  %closing_s11995 = alloca i8, align 2
  %previous_s11996 = alloca i32
  %child_s11997 = alloca i32
  %key_s11998 = alloca [8 x i8], align 8  ; record type
  %t60 = alloca i32  ; copy-in/copy-out temp
  %t116 = alloca [8 x i8]  ; record aggregate
  %t154 = alloca i32  ; copy-in/copy-out temp
  %t292 = alloca i32  ; copy-in/copy-out temp
  %t340 = alloca i32  ; copy-in/copy-out temp
  %t353 = alloca i32  ; copy-in/copy-out temp
  %t366 = alloca i32  ; copy-in/copy-out temp
  %t375 = alloca i32  ; copy-in/copy-out temp
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i32 %p0, ptr %depth_s11993
  %item_s11994 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:371:10]
  ; VAR Closing : i8
  ; [sparrow-json.adb:372:10]
  ; VAR Previous : i32
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %previous_s11996
  ; [sparrow-json.adb:373:10]
  ; VAR Child : i32
  ; [sparrow-json.adb:374:10]
  ; VAR Key : ptr
  %t7 = getelementptr i8, ptr %key_s11998, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 8, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %key_s11998, i64 0
  %t9 = add i32 0, 1
  %t12 = icmp sge i32 %t9, 1
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L51, label %L50, !prof !1
L50:
  br label %L52
L52:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L51:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; First default
  store i32 %t9, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L54, label %L53, !prof !1
L53:
  br label %L52  ; bound check
L54:
  %t23 = getelementptr i8, ptr %t8, i64 4  ; Last default
  store i32 %t17, ptr %t23
  ; [sparrow-json.adb:376:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11994  ; assignment
  ; [sparrow-json.adb:377:10]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:378:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load i8, ptr %__frame.failed_s11955
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_check58
Lorelse_check58:
  br i1 %t27, label %Lorelse_done57, label %Lorelse_right56
Lorelse_right56:
  %t28 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge59
Lorelse_merge59:
  br label %Lorelse_done57
Lorelse_done57:
  %t30 = phi i1 [ true, %Lorelse_check58 ], [ %t29, %Lorelse_merge59 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-json.adb:379:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:380:13]
  ; RETURN from Parse_Value
  ret void
L61:
  br label %L55
  ; -- END IF
L55:
  ; [sparrow-json.adb:383:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t35 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 7 alternative(s): 17 switch entry(s), 0 range compare(s)
  switch i8 %t35, label %L69 [ i8 123, label %L63 i8 91, label %L63 i8 34, label %L64 i8 116, label %L65 i8 102, label %L66 i8 110, label %L67 i8 45, label %L68 i8 48, label %L68 i8 49, label %L68 i8 50, label %L68 i8 51, label %L68 i8 52, label %L68 i8 53, label %L68 i8 54, label %L68 i8 55, label %L68 i8 56, label %L68 i8 57, label %L68 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L63)
L63:
  ; [sparrow-json.adb:385:16]
  ; ASSIGN Closing :=
  ; [sparrow-json.adb:385:28]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t36 = call i8 @current_s11957(ptr %__parent_frame)
  %t37 = add i8 0, 123
  %t38 = icmp eq i8 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L71, label %L72  ; IF expression condition
L71:
  %t41 = add i8 0, 125
  br label %L73
L73:
  br label %L70
L72:
  %t42 = add i8 0, 93
  br label %L74
L74:
  br label %L70
L70:
  %t43 = phi i8 [ %t41, %L73 ], [ %t42, %L74 ]
  %t47 = zext i8 %t43 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 255
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L76, label %L75, !prof !1
L75:
  br label %L52  ; bound check
L76:
  store i8 %t43, ptr %closing_s11995  ; assignment
  ; [sparrow-json.adb:386:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  ; [sparrow-json.adb:386:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t51 = load i8, ptr %closing_s11995
  %t52 = add i8 0, 125
  %t53 = icmp eq i8 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L78, label %L79  ; IF expression condition
L78:
  br label %L80
L80:
  br label %L77
L79:
  br label %L81
L81:
  br label %L77
L77:
  %t58 = phi i8 [ 6, %L80 ], [ 5, %L81 ]
  %t61 = load i32, ptr %item_s11994
  store i32 %t61, ptr %t60  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 %t58, ptr %t60)
  %t62 = load i32, ptr %t60  ; copy-out
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 1048576
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L83, label %L82, !prof !1
L82:
  br label %L52  ; bound check
L83:
  store i32 %t62, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:387:16]
  ; IF statement
  ; -- evaluate condition
  %t68 = load i8, ptr %__frame.failed_s11955
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L85, label %L86  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L85:
  ; [sparrow-json.adb:388:19]
  ; RETURN from Parse_Value
  ret void
L86:
  br label %L84
  ; -- END IF
L84:
  ; [sparrow-json.adb:391:16]
  ; ASSIGN Next :=
  %t70 = load i32, ptr %__frame.next_s11954
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L87, label %L88, !prof !0
L87:
  br label %L52  ; arithmetic overflow
L88:
  %t79 = icmp sge i32 %t74, 1
  %t80 = icmp sle i32 %t74, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L90, label %L89, !prof !1
L89:
  br label %L52  ; bound check
L90:
  store i32 %t74, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:392:16]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:393:16]
  ; IF statement
  ; -- evaluate condition
  %t82 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t84 = icmp ne i8 %t82, 0
  %t85 = xor i1 %t84, 1
  %t83 = zext i1 %t85 to i8
  %t86 = icmp ne i8 %t83, 0
  br label %Landthen_check94
Landthen_check94:
  br i1 %t86, label %Landthen_right92, label %Landthen_done93
Landthen_right92:
  %t87 = call i8 @current_s11957(ptr %__parent_frame)
  %t88 = load i8, ptr %closing_s11995
  %t89 = icmp eq i8 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br label %Landthen_merge95
Landthen_merge95:
  br label %Landthen_done93
Landthen_done93:
  %t92 = phi i1 [ false, %Landthen_check94 ], [ %t91, %Landthen_merge95 ]
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L96, label %L97  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L96:
  ; [sparrow-json.adb:394:19]
  ; ASSIGN Next :=
  %t95 = load i32, ptr %__frame.next_s11954
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L98, label %L99, !prof !0
L98:
  br label %L52  ; arithmetic overflow
L99:
  %t104 = icmp sge i32 %t99, 1
  %t105 = icmp sle i32 %t99, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L101, label %L100, !prof !1
L100:
  br label %L52  ; bound check
L101:
  store i32 %t99, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:395:19]
  ; RETURN from Parse_Value
  ret void
L97:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-json.adb:398:16]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
  ; -- loop header (L102)
L102:
  br label %L103
  ; -- loop body (L103)
L103:
  ; [sparrow-json.adb:399:19]
  ; IF statement
  ; -- evaluate condition
  %t108 = load i32, ptr %depth_s11993, !range !9
  %t110 = icmp eq i32 %t108, 64
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-json.adb:400:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:401:22]
  ; RETURN from Parse_Value
  ret void
L107:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-json.adb:404:19]
  ; ASSIGN Key :=
  %t117 = getelementptr i8, ptr %t116, i64 0  ; field
  %t118 = add i32 0, 1
  %t121 = icmp sge i32 %t118, 1
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L109, label %L108, !prof !1
L108:
  br label %L52  ; bound check
L109:
  store i32 %t118, ptr %t117
  %t124 = getelementptr i8, ptr %t116, i64 4  ; field
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L111, label %L110, !prof !1
L110:
  br label %L52  ; bound check
L111:
  store i32 %t125, ptr %t124
  call void @llvm.memmove.p0.p0.i64(ptr %key_s11998, ptr %t116, i64 8, i1 false)
  ; [sparrow-json.adb:405:19]
  ; IF statement
  ; -- evaluate condition
  %t132 = load i8, ptr %closing_s11995
  %t133 = add i8 0, 125
  %t134 = icmp eq i8 %t132, %t133
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L113, label %L114  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L113:
  ; [sparrow-json.adb:406:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:407:22]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:408:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:409:22]
  ; CALL Expect
  ; apply Expect (procedure)
  %t138 = add i8 0, 58
  %t141 = zext i8 %t138 to i32
  %t142 = icmp sge i32 %t141, 0
  %t143 = icmp sle i32 %t141, 255
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L116, label %L115, !prof !1
L115:
  br label %L52  ; bound check
L116:
  call void @expect_s11959(ptr %__parent_frame, i8 %t138)
  ; [sparrow-json.adb:410:22]
  ; IF statement
  ; -- evaluate condition
  %t145 = load i8, ptr %__frame.failed_s11955
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-json.adb:411:25]
  ; RETURN from Parse_Value
  ret void
L119:
  br label %L117
  ; -- END IF
L117:
  br label %L112
L114:
  br label %L112
  ; -- END IF
L112:
  ; [sparrow-json.adb:415:19]
  ; CALL Parse_Value
  ; apply Parse_Value (procedure)
  %t147 = load i32, ptr %depth_s11993, !range !9
  %t148 = add i32 0, 1
  %t150 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t147, i32 %t148)
  %t151 = extractvalue {i32, i1} %t150, 0
  %t152 = extractvalue {i32, i1} %t150, 1
  br i1 %t152, label %L120, label %L121, !prof !0
L120:
  br label %L52  ; arithmetic overflow
L121:
  %t155 = load i32, ptr %child_s11997
  store i32 %t155, ptr %t154  ; copy-in
  call void @parse_value_s11992.rec5(ptr %__parent_frame, i32 %t151, ptr %t154)
  %t156 = load i32, ptr %t154  ; copy-out
  %t159 = icmp sge i32 %t156, 0
  %t160 = icmp sle i32 %t156, 1048576
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L123, label %L122, !prof !1
L122:
  br label %L52  ; bound check
L123:
  store i32 %t156, ptr %child_s11997  ; OUT param copy-back
  ; [sparrow-json.adb:416:19]
  ; IF statement
  ; -- evaluate condition
  %t162 = load i8, ptr %__frame.failed_s11955
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-json.adb:417:22]
  ; RETURN from Parse_Value
  ret void
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-json.adb:420:19]
  ; ASSIGN .Key :=
  %t165 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t166 = load {ptr, ptr}, ptr %t165  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t166, 0
  %a.bounds = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t173 = icmp eq ptr %a.data, null
  br i1 %t173, label %L127, label %L128, !prof !0
L127:
  br label %L52  ; access check (null dereference)
L128:
  %t174 = load i32, ptr %child_s11997
  %a.last = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first to i64
  %t177 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L129, label %L130, !prof !0
L129:
  br label %L52  ; index check failed
L130:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t188 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t188, ptr %key_s11998, i64 8, i1 false)
  ; [sparrow-json.adb:421:19]
  ; IF statement
  ; -- evaluate condition
  %t191 = load i32, ptr %previous_s11996, !range !7
  %t193 = icmp eq i32 %t191, 0
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-json.adb:422:22]
  ; ASSIGN .First_Child :=
  %t197 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t198 = load {ptr, ptr}, ptr %t197  ; .Nodes
  %a.data.199 = extractvalue {ptr, ptr} %t198, 0
  %a.bounds.200 = extractvalue {ptr, ptr} %t198, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.200, i32 1
  %a1.last.204 = load i32, ptr %a1.last.addr.203
  %t205 = icmp eq ptr %a.data.199, null
  br i1 %t205, label %L134, label %L135, !prof !0
L134:
  br label %L52  ; access check (null dereference)
L135:
  %t206 = load i32, ptr %item_s11994
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.202 to i64
  %t209 = sext i32 %a1.last.204 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L136, label %L137, !prof !0
L136:
  br label %L52  ; index check failed
L137:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.202 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds [25 x i8], ptr %a.data.199, i64 %elt.offset.218  ; &A (I) (composite component)
  %t220 = getelementptr i8, ptr %a.elt.addr.219, i64 17  ; field
  %t221 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t221, ptr %t220  ; assignment
  br label %L131
L133:
  ; -- ELSE branch
  ; [sparrow-json.adb:424:22]
  ; ASSIGN .Next_Sibling :=
  %t223 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t224 = load {ptr, ptr}, ptr %t223  ; .Nodes
  %a.data.225 = extractvalue {ptr, ptr} %t224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp eq ptr %a.data.225, null
  br i1 %t231, label %L138, label %L139, !prof !0
L138:
  br label %L52  ; access check (null dereference)
L139:
  %t232 = load i32, ptr %previous_s11996, !range !7
  %a.last.233 = sext i32 %t232 to i64
  %t234 = sext i32 %a1.first.228 to i64
  %t235 = sext i32 %a1.last.230 to i64
  %index.offset.236 = sub i64 %a.last.233, %t234  ; index - first
  %t237 = sub i64 %t235, %t234
  %t238 = add i64 %t237, 1
  %t239 = icmp slt i64 %t238, 1
  %index.room.240 = select i1 %t239, i64 0, i64 %t238  ; the elements
  %index.outside.241 = icmp uge i64 %index.offset.236, %index.room.240
  br i1 %index.outside.241, label %L140, label %L141, !prof !0
L140:
  br label %L52  ; index check failed
L141:
  %t242 = sext i32 %t232 to i64
  %t243 = sext i32 %a1.first.228 to i64
  %elt.offset.244 = sub nsw i64 %t242, %t243  ; index - A'FIRST
  %a.elt.addr.245 = getelementptr inbounds [25 x i8], ptr %a.data.225, i64 %elt.offset.244  ; &A (I) (composite component)
  %t246 = getelementptr i8, ptr %a.elt.addr.245, i64 21  ; field
  %t247 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t247, ptr %t246  ; assignment
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-json.adb:426:19]
  ; ASSIGN Previous :=
  %t248 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t248, ptr %previous_s11996  ; assignment
  ; [sparrow-json.adb:428:19]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:429:19]
  ; IF statement
  ; -- evaluate condition
  %t250 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L143, label %L144  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L143:
  ; [sparrow-json.adb:430:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:431:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:432:19]
L144:
  %t254 = call i8 @current_s11957(ptr %__parent_frame)
  %t255 = load i8, ptr %closing_s11995
  %t256 = icmp eq i8 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L145, label %L146  ; ELSIF cond
L145:
  ; [sparrow-json.adb:433:22]
  ; ASSIGN Next :=
  %t259 = load i32, ptr %__frame.next_s11954
  %t260 = add i32 0, 1
  %t262 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t259, i32 %t260)
  %t263 = extractvalue {i32, i1} %t262, 0
  %t264 = extractvalue {i32, i1} %t262, 1
  br i1 %t264, label %L147, label %L148, !prof !0
L147:
  br label %L52  ; arithmetic overflow
L148:
  %t268 = icmp sge i32 %t263, 1
  %t269 = icmp sle i32 %t263, 2147483647
  %t270 = and i1 %t268, %t269
  br i1 %t270, label %L150, label %L149, !prof !1
L149:
  br label %L52  ; bound check
L150:
  store i32 %t263, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:434:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #2
  ; [sparrow-json.adb:435:19]
L146:
  %t271 = call i8 @current_s11957(ptr %__parent_frame)
  %t272 = add i8 0, 44
  %t273 = icmp ne i8 %t271, %t272
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L151, label %L152  ; ELSIF cond
L151:
  ; [sparrow-json.adb:436:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:437:22]
  ; RETURN from Parse_Value
  ret void
L152:
  br label %L142
  ; -- END IF
L142:
  ; [sparrow-json.adb:440:19]
  ; ASSIGN Next :=
  %t278 = load i32, ptr %__frame.next_s11954
  %t279 = add i32 0, 1
  %t281 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L153, label %L154, !prof !0
L153:
  br label %L52  ; arithmetic overflow
L154:
  %t287 = icmp sge i32 %t282, 1
  %t288 = icmp sle i32 %t282, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L156, label %L155, !prof !1
L155:
  br label %L52  ; bound check
L156:
  store i32 %t282, ptr %__frame.next_s11954  ; assignment
  ; -- back to loop header
  br label %L102
  ; -- END LOOP (L104)
L104:
  br label %L62
  ; -- alternative #2 body (L64)
L64:
  ; [sparrow-json.adb:443:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t293 = load i32, ptr %item_s11994
  store i32 %t293, ptr %t292  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 4, ptr %t292)
  %t294 = load i32, ptr %t292  ; copy-out
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 1048576
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L158, label %L157, !prof !1
L157:
  br label %L52  ; bound check
L158:
  store i32 %t294, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:444:16]
  ; IF statement
  ; -- evaluate condition
  %t300 = load i8, ptr %__frame.failed_s11955
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-json.adb:445:19]
  ; RETURN from Parse_Value
  ret void
L161:
  br label %L159
  ; -- END IF
L159:
  ; [sparrow-json.adb:447:16]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:448:16]
  ; IF statement
  ; -- evaluate condition
  %t303 = load i8, ptr %__frame.failed_s11955
  %t305 = icmp ne i8 %t303, 0
  %t306 = xor i1 %t305, 1
  %t304 = zext i1 %t306 to i8
  %t307 = icmp ne i8 %t304, 0
  br i1 %t307, label %L163, label %L164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L163:
  ; [sparrow-json.adb:449:19]
  ; ASSIGN .Value :=
  %t309 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t310 = load {ptr, ptr}, ptr %t309  ; .Nodes
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = icmp eq ptr %a.data.311, null
  br i1 %t317, label %L165, label %L166, !prof !0
L165:
  br label %L52  ; access check (null dereference)
L166:
  %t318 = load i32, ptr %item_s11994
  %a.last.319 = sext i32 %t318 to i64
  %t320 = sext i32 %a1.first.314 to i64
  %t321 = sext i32 %a1.last.316 to i64
  %index.offset.322 = sub i64 %a.last.319, %t320  ; index - first
  %t323 = sub i64 %t321, %t320
  %t324 = add i64 %t323, 1
  %t325 = icmp slt i64 %t324, 1
  %index.room.326 = select i1 %t325, i64 0, i64 %t324  ; the elements
  %index.outside.327 = icmp uge i64 %index.offset.322, %index.room.326
  br i1 %index.outside.327, label %L167, label %L168, !prof !0
L167:
  br label %L52  ; index check failed
L168:
  %t328 = sext i32 %t318 to i64
  %t329 = sext i32 %a1.first.314 to i64
  %elt.offset.330 = sub nsw i64 %t328, %t329  ; index - A'FIRST
  %a.elt.addr.331 = getelementptr inbounds [25 x i8], ptr %a.data.311, i64 %elt.offset.330  ; &A (I) (composite component)
  %t332 = getelementptr i8, ptr %a.elt.addr.331, i64 9  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t332, ptr %key_s11998, i64 8, i1 false)
  br label %L162
L164:
  br label %L162
  ; -- END IF
L162:
  br label %L62
  ; -- alternative #3 body (L65)
L65:
  ; [sparrow-json.adb:452:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t335 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t341 = load i32, ptr %item_s11994
  store i32 %t341, ptr %t340  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat, i8 1, ptr %t340)
  %t342 = load i32, ptr %t340  ; copy-out
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 1048576
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L170, label %L169, !prof !1
L169:
  br label %L52  ; bound check
L170:
  store i32 %t342, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #4 body (L66)
L66:
  ; [sparrow-json.adb:454:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t348 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %t348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr @.bnd2, 1
  %t354 = load i32, ptr %item_s11994
  store i32 %t354, ptr %t353  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.350, i8 2, ptr %t353)
  %t355 = load i32, ptr %t353  ; copy-out
  %t358 = icmp sge i32 %t355, 0
  %t359 = icmp sle i32 %t355, 1048576
  %t360 = and i1 %t358, %t359
  br i1 %t360, label %L172, label %L171, !prof !1
L171:
  br label %L52  ; bound check
L172:
  store i32 %t355, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #5 body (L67)
L67:
  ; [sparrow-json.adb:456:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t361 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.362 = insertvalue {ptr, ptr} undef, ptr %t361, 0
  %fat.363 = insertvalue {ptr, ptr} %fat.data.362, ptr @.bnd3, 1
  %t367 = load i32, ptr %item_s11994
  store i32 %t367, ptr %t366  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.363, i8 0, ptr %t366)
  %t368 = load i32, ptr %t366  ; copy-out
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 1048576
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L174, label %L173, !prof !1
L173:
  br label %L52  ; bound check
L174:
  store i32 %t368, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #6 body (L68)
L68:
  ; [sparrow-json.adb:458:16]
  ; CALL Parse_Number
  ; apply Parse_Number (procedure)
  %t376 = load i32, ptr %item_s11994
  store i32 %t376, ptr %t375  ; copy-in
  call void @parse_number_s11987(ptr %__parent_frame, ptr %t375)
  %t377 = load i32, ptr %t375  ; copy-out
  %t380 = icmp sge i32 %t377, 0
  %t381 = icmp sle i32 %t377, 1048576
  %t382 = and i1 %t380, %t381
  br i1 %t382, label %L176, label %L175, !prof !1
L175:
  br label %L52  ; bound check
L176:
  store i32 %t377, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #7 body (L69)
L69:
  ; [sparrow-json.adb:460:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L62
  ; -- END CASE (L62)
L62:
  ret void
}


; recursion copy 5 of 5: Parse_Value
define internal void @parse_value_s11992.rec5(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) alwaysinline {
entry:
  %depth_s11993 = alloca i32
  %closing_s11995 = alloca i8, align 2
  %previous_s11996 = alloca i32
  %child_s11997 = alloca i32
  %key_s11998 = alloca [8 x i8], align 8  ; record type
  %t60 = alloca i32  ; copy-in/copy-out temp
  %t116 = alloca [8 x i8]  ; record aggregate
  %t154 = alloca i32  ; copy-in/copy-out temp
  %t292 = alloca i32  ; copy-in/copy-out temp
  %t340 = alloca i32  ; copy-in/copy-out temp
  %t353 = alloca i32  ; copy-in/copy-out temp
  %t366 = alloca i32  ; copy-in/copy-out temp
  %t375 = alloca i32  ; copy-in/copy-out temp
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i32 %p0, ptr %depth_s11993
  %item_s11994 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:371:10]
  ; VAR Closing : i8
  ; [sparrow-json.adb:372:10]
  ; VAR Previous : i32
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %previous_s11996
  ; [sparrow-json.adb:373:10]
  ; VAR Child : i32
  ; [sparrow-json.adb:374:10]
  ; VAR Key : ptr
  %t7 = getelementptr i8, ptr %key_s11998, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 8, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %key_s11998, i64 0
  %t9 = add i32 0, 1
  %t12 = icmp sge i32 %t9, 1
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L51, label %L50, !prof !1
L50:
  br label %L52
L52:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L51:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; First default
  store i32 %t9, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L54, label %L53, !prof !1
L53:
  br label %L52  ; bound check
L54:
  %t23 = getelementptr i8, ptr %t8, i64 4  ; Last default
  store i32 %t17, ptr %t23
  ; [sparrow-json.adb:376:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11994  ; assignment
  ; [sparrow-json.adb:377:10]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:378:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load i8, ptr %__frame.failed_s11955
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_check58
Lorelse_check58:
  br i1 %t27, label %Lorelse_done57, label %Lorelse_right56
Lorelse_right56:
  %t28 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge59
Lorelse_merge59:
  br label %Lorelse_done57
Lorelse_done57:
  %t30 = phi i1 [ true, %Lorelse_check58 ], [ %t29, %Lorelse_merge59 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-json.adb:379:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:380:13]
  ; RETURN from Parse_Value
  ret void
L61:
  br label %L55
  ; -- END IF
L55:
  ; [sparrow-json.adb:383:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t35 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 7 alternative(s): 17 switch entry(s), 0 range compare(s)
  switch i8 %t35, label %L69 [ i8 123, label %L63 i8 91, label %L63 i8 34, label %L64 i8 116, label %L65 i8 102, label %L66 i8 110, label %L67 i8 45, label %L68 i8 48, label %L68 i8 49, label %L68 i8 50, label %L68 i8 51, label %L68 i8 52, label %L68 i8 53, label %L68 i8 54, label %L68 i8 55, label %L68 i8 56, label %L68 i8 57, label %L68 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L63)
L63:
  ; [sparrow-json.adb:385:16]
  ; ASSIGN Closing :=
  ; [sparrow-json.adb:385:28]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t36 = call i8 @current_s11957(ptr %__parent_frame)
  %t37 = add i8 0, 123
  %t38 = icmp eq i8 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L71, label %L72  ; IF expression condition
L71:
  %t41 = add i8 0, 125
  br label %L73
L73:
  br label %L70
L72:
  %t42 = add i8 0, 93
  br label %L74
L74:
  br label %L70
L70:
  %t43 = phi i8 [ %t41, %L73 ], [ %t42, %L74 ]
  %t47 = zext i8 %t43 to i32
  %t48 = icmp sge i32 %t47, 0
  %t49 = icmp sle i32 %t47, 255
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L76, label %L75, !prof !1
L75:
  br label %L52  ; bound check
L76:
  store i8 %t43, ptr %closing_s11995  ; assignment
  ; [sparrow-json.adb:386:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  ; [sparrow-json.adb:386:27]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t51 = load i8, ptr %closing_s11995
  %t52 = add i8 0, 125
  %t53 = icmp eq i8 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L78, label %L79  ; IF expression condition
L78:
  br label %L80
L80:
  br label %L77
L79:
  br label %L81
L81:
  br label %L77
L77:
  %t58 = phi i8 [ 6, %L80 ], [ 5, %L81 ]
  %t61 = load i32, ptr %item_s11994
  store i32 %t61, ptr %t60  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 %t58, ptr %t60)
  %t62 = load i32, ptr %t60  ; copy-out
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 1048576
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L83, label %L82, !prof !1
L82:
  br label %L52  ; bound check
L83:
  store i32 %t62, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:387:16]
  ; IF statement
  ; -- evaluate condition
  %t68 = load i8, ptr %__frame.failed_s11955
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L85, label %L86  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L85:
  ; [sparrow-json.adb:388:19]
  ; RETURN from Parse_Value
  ret void
L86:
  br label %L84
  ; -- END IF
L84:
  ; [sparrow-json.adb:391:16]
  ; ASSIGN Next :=
  %t70 = load i32, ptr %__frame.next_s11954
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L87, label %L88, !prof !0
L87:
  br label %L52  ; arithmetic overflow
L88:
  %t79 = icmp sge i32 %t74, 1
  %t80 = icmp sle i32 %t74, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L90, label %L89, !prof !1
L89:
  br label %L52  ; bound check
L90:
  store i32 %t74, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:392:16]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:393:16]
  ; IF statement
  ; -- evaluate condition
  %t82 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t84 = icmp ne i8 %t82, 0
  %t85 = xor i1 %t84, 1
  %t83 = zext i1 %t85 to i8
  %t86 = icmp ne i8 %t83, 0
  br label %Landthen_check94
Landthen_check94:
  br i1 %t86, label %Landthen_right92, label %Landthen_done93
Landthen_right92:
  %t87 = call i8 @current_s11957(ptr %__parent_frame)
  %t88 = load i8, ptr %closing_s11995
  %t89 = icmp eq i8 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br label %Landthen_merge95
Landthen_merge95:
  br label %Landthen_done93
Landthen_done93:
  %t92 = phi i1 [ false, %Landthen_check94 ], [ %t91, %Landthen_merge95 ]
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br i1 %t94, label %L96, label %L97  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L96:
  ; [sparrow-json.adb:394:19]
  ; ASSIGN Next :=
  %t95 = load i32, ptr %__frame.next_s11954
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L98, label %L99, !prof !0
L98:
  br label %L52  ; arithmetic overflow
L99:
  %t104 = icmp sge i32 %t99, 1
  %t105 = icmp sle i32 %t99, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L101, label %L100, !prof !1
L100:
  br label %L52  ; bound check
L101:
  store i32 %t99, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:395:19]
  ; RETURN from Parse_Value
  ret void
L97:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-json.adb:398:16]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
  ; -- loop header (L102)
L102:
  br label %L103
  ; -- loop body (L103)
L103:
  ; [sparrow-json.adb:399:19]
  ; IF statement
  ; -- evaluate condition
  %t108 = load i32, ptr %depth_s11993, !range !9
  %t110 = icmp eq i32 %t108, 64
  %t111 = zext i1 %t110 to i8
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-json.adb:400:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:401:22]
  ; RETURN from Parse_Value
  ret void
L107:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-json.adb:404:19]
  ; ASSIGN Key :=
  %t117 = getelementptr i8, ptr %t116, i64 0  ; field
  %t118 = add i32 0, 1
  %t121 = icmp sge i32 %t118, 1
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L109, label %L108, !prof !1
L108:
  br label %L52  ; bound check
L109:
  store i32 %t118, ptr %t117
  %t124 = getelementptr i8, ptr %t116, i64 4  ; field
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L111, label %L110, !prof !1
L110:
  br label %L52  ; bound check
L111:
  store i32 %t125, ptr %t124
  call void @llvm.memmove.p0.p0.i64(ptr %key_s11998, ptr %t116, i64 8, i1 false)
  ; [sparrow-json.adb:405:19]
  ; IF statement
  ; -- evaluate condition
  %t132 = load i8, ptr %closing_s11995
  %t133 = add i8 0, 125
  %t134 = icmp eq i8 %t132, %t133
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L113, label %L114  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L113:
  ; [sparrow-json.adb:406:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:407:22]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:408:22]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:409:22]
  ; CALL Expect
  ; apply Expect (procedure)
  %t138 = add i8 0, 58
  %t141 = zext i8 %t138 to i32
  %t142 = icmp sge i32 %t141, 0
  %t143 = icmp sle i32 %t141, 255
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L116, label %L115, !prof !1
L115:
  br label %L52  ; bound check
L116:
  call void @expect_s11959(ptr %__parent_frame, i8 %t138)
  ; [sparrow-json.adb:410:22]
  ; IF statement
  ; -- evaluate condition
  %t145 = load i8, ptr %__frame.failed_s11955
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-json.adb:411:25]
  ; RETURN from Parse_Value
  ret void
L119:
  br label %L117
  ; -- END IF
L117:
  br label %L112
L114:
  br label %L112
  ; -- END IF
L112:
  ; [sparrow-json.adb:415:19]
  ; CALL Parse_Value
  ; apply Parse_Value (procedure)
  %t147 = load i32, ptr %depth_s11993, !range !9
  %t148 = add i32 0, 1
  %t150 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t147, i32 %t148)
  %t151 = extractvalue {i32, i1} %t150, 0
  %t152 = extractvalue {i32, i1} %t150, 1
  br i1 %t152, label %L120, label %L121, !prof !0
L120:
  br label %L52  ; arithmetic overflow
L121:
  %t155 = load i32, ptr %child_s11997
  store i32 %t155, ptr %t154  ; copy-in
  call void @parse_value_s11992(ptr %__parent_frame, i32 %t151, ptr %t154)
  %t156 = load i32, ptr %t154  ; copy-out
  %t159 = icmp sge i32 %t156, 0
  %t160 = icmp sle i32 %t156, 1048576
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L123, label %L122, !prof !1
L122:
  br label %L52  ; bound check
L123:
  store i32 %t156, ptr %child_s11997  ; OUT param copy-back
  ; [sparrow-json.adb:416:19]
  ; IF statement
  ; -- evaluate condition
  %t162 = load i8, ptr %__frame.failed_s11955
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-json.adb:417:22]
  ; RETURN from Parse_Value
  ret void
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-json.adb:420:19]
  ; ASSIGN .Key :=
  %t165 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t166 = load {ptr, ptr}, ptr %t165  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t166, 0
  %a.bounds = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t173 = icmp eq ptr %a.data, null
  br i1 %t173, label %L127, label %L128, !prof !0
L127:
  br label %L52  ; access check (null dereference)
L128:
  %t174 = load i32, ptr %child_s11997
  %a.last = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first to i64
  %t177 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L129, label %L130, !prof !0
L129:
  br label %L52  ; index check failed
L130:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t188 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t188, ptr %key_s11998, i64 8, i1 false)
  ; [sparrow-json.adb:421:19]
  ; IF statement
  ; -- evaluate condition
  %t191 = load i32, ptr %previous_s11996, !range !7
  %t193 = icmp eq i32 %t191, 0
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-json.adb:422:22]
  ; ASSIGN .First_Child :=
  %t197 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t198 = load {ptr, ptr}, ptr %t197  ; .Nodes
  %a.data.199 = extractvalue {ptr, ptr} %t198, 0
  %a.bounds.200 = extractvalue {ptr, ptr} %t198, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.200, i32 1
  %a1.last.204 = load i32, ptr %a1.last.addr.203
  %t205 = icmp eq ptr %a.data.199, null
  br i1 %t205, label %L134, label %L135, !prof !0
L134:
  br label %L52  ; access check (null dereference)
L135:
  %t206 = load i32, ptr %item_s11994
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.202 to i64
  %t209 = sext i32 %a1.last.204 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L136, label %L137, !prof !0
L136:
  br label %L52  ; index check failed
L137:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.202 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds [25 x i8], ptr %a.data.199, i64 %elt.offset.218  ; &A (I) (composite component)
  %t220 = getelementptr i8, ptr %a.elt.addr.219, i64 17  ; field
  %t221 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t221, ptr %t220  ; assignment
  br label %L131
L133:
  ; -- ELSE branch
  ; [sparrow-json.adb:424:22]
  ; ASSIGN .Next_Sibling :=
  %t223 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t224 = load {ptr, ptr}, ptr %t223  ; .Nodes
  %a.data.225 = extractvalue {ptr, ptr} %t224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp eq ptr %a.data.225, null
  br i1 %t231, label %L138, label %L139, !prof !0
L138:
  br label %L52  ; access check (null dereference)
L139:
  %t232 = load i32, ptr %previous_s11996, !range !7
  %a.last.233 = sext i32 %t232 to i64
  %t234 = sext i32 %a1.first.228 to i64
  %t235 = sext i32 %a1.last.230 to i64
  %index.offset.236 = sub i64 %a.last.233, %t234  ; index - first
  %t237 = sub i64 %t235, %t234
  %t238 = add i64 %t237, 1
  %t239 = icmp slt i64 %t238, 1
  %index.room.240 = select i1 %t239, i64 0, i64 %t238  ; the elements
  %index.outside.241 = icmp uge i64 %index.offset.236, %index.room.240
  br i1 %index.outside.241, label %L140, label %L141, !prof !0
L140:
  br label %L52  ; index check failed
L141:
  %t242 = sext i32 %t232 to i64
  %t243 = sext i32 %a1.first.228 to i64
  %elt.offset.244 = sub nsw i64 %t242, %t243  ; index - A'FIRST
  %a.elt.addr.245 = getelementptr inbounds [25 x i8], ptr %a.data.225, i64 %elt.offset.244  ; &A (I) (composite component)
  %t246 = getelementptr i8, ptr %a.elt.addr.245, i64 21  ; field
  %t247 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t247, ptr %t246  ; assignment
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-json.adb:426:19]
  ; ASSIGN Previous :=
  %t248 = load i32, ptr %child_s11997
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t248, ptr %previous_s11996  ; assignment
  ; [sparrow-json.adb:428:19]
  ; CALL Skip_Whitespace
  ; apply Skip_Whitespace (procedure)
  call void @skip_whitespace_s11961(ptr %__parent_frame)
  ; [sparrow-json.adb:429:19]
  ; IF statement
  ; -- evaluate condition
  %t250 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L143, label %L144  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L143:
  ; [sparrow-json.adb:430:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:431:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:432:19]
L144:
  %t254 = call i8 @current_s11957(ptr %__parent_frame)
  %t255 = load i8, ptr %closing_s11995
  %t256 = icmp eq i8 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L145, label %L146  ; ELSIF cond
L145:
  ; [sparrow-json.adb:433:22]
  ; ASSIGN Next :=
  %t259 = load i32, ptr %__frame.next_s11954
  %t260 = add i32 0, 1
  %t262 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t259, i32 %t260)
  %t263 = extractvalue {i32, i1} %t262, 0
  %t264 = extractvalue {i32, i1} %t262, 1
  br i1 %t264, label %L147, label %L148, !prof !0
L147:
  br label %L52  ; arithmetic overflow
L148:
  %t268 = icmp sge i32 %t263, 1
  %t269 = icmp sle i32 %t263, 2147483647
  %t270 = and i1 %t268, %t269
  br i1 %t270, label %L150, label %L149, !prof !1
L149:
  br label %L52  ; bound check
L150:
  store i32 %t263, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:434:22]
  ; RETURN from Parse_Value
  ret void

  ; -- ELSIF #2
  ; [sparrow-json.adb:435:19]
L146:
  %t271 = call i8 @current_s11957(ptr %__parent_frame)
  %t272 = add i8 0, 44
  %t273 = icmp ne i8 %t271, %t272
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L151, label %L152  ; ELSIF cond
L151:
  ; [sparrow-json.adb:436:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:437:22]
  ; RETURN from Parse_Value
  ret void
L152:
  br label %L142
  ; -- END IF
L142:
  ; [sparrow-json.adb:440:19]
  ; ASSIGN Next :=
  %t278 = load i32, ptr %__frame.next_s11954
  %t279 = add i32 0, 1
  %t281 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L153, label %L154, !prof !0
L153:
  br label %L52  ; arithmetic overflow
L154:
  %t287 = icmp sge i32 %t282, 1
  %t288 = icmp sle i32 %t282, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L156, label %L155, !prof !1
L155:
  br label %L52  ; bound check
L156:
  store i32 %t282, ptr %__frame.next_s11954  ; assignment
  ; -- back to loop header
  br label %L102
  ; -- END LOOP (L104)
L104:
  br label %L62
  ; -- alternative #2 body (L64)
L64:
  ; [sparrow-json.adb:443:16]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t293 = load i32, ptr %item_s11994
  store i32 %t293, ptr %t292  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 4, ptr %t292)
  %t294 = load i32, ptr %t292  ; copy-out
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 1048576
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L158, label %L157, !prof !1
L157:
  br label %L52  ; bound check
L158:
  store i32 %t294, ptr %item_s11994  ; OUT param copy-back
  ; [sparrow-json.adb:444:16]
  ; IF statement
  ; -- evaluate condition
  %t300 = load i8, ptr %__frame.failed_s11955
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-json.adb:445:19]
  ; RETURN from Parse_Value
  ret void
L161:
  br label %L159
  ; -- END IF
L159:
  ; [sparrow-json.adb:447:16]
  ; CALL Parse_String
  ; apply Parse_String (procedure)
  call void @parse_string_s11976(ptr %__parent_frame, ptr %key_s11998)
  ; [sparrow-json.adb:448:16]
  ; IF statement
  ; -- evaluate condition
  %t303 = load i8, ptr %__frame.failed_s11955
  %t305 = icmp ne i8 %t303, 0
  %t306 = xor i1 %t305, 1
  %t304 = zext i1 %t306 to i8
  %t307 = icmp ne i8 %t304, 0
  br i1 %t307, label %L163, label %L164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L163:
  ; [sparrow-json.adb:449:19]
  ; ASSIGN .Value :=
  %t309 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t310 = load {ptr, ptr}, ptr %t309  ; .Nodes
  %a.data.311 = extractvalue {ptr, ptr} %t310, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %t310, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = icmp eq ptr %a.data.311, null
  br i1 %t317, label %L165, label %L166, !prof !0
L165:
  br label %L52  ; access check (null dereference)
L166:
  %t318 = load i32, ptr %item_s11994
  %a.last.319 = sext i32 %t318 to i64
  %t320 = sext i32 %a1.first.314 to i64
  %t321 = sext i32 %a1.last.316 to i64
  %index.offset.322 = sub i64 %a.last.319, %t320  ; index - first
  %t323 = sub i64 %t321, %t320
  %t324 = add i64 %t323, 1
  %t325 = icmp slt i64 %t324, 1
  %index.room.326 = select i1 %t325, i64 0, i64 %t324  ; the elements
  %index.outside.327 = icmp uge i64 %index.offset.322, %index.room.326
  br i1 %index.outside.327, label %L167, label %L168, !prof !0
L167:
  br label %L52  ; index check failed
L168:
  %t328 = sext i32 %t318 to i64
  %t329 = sext i32 %a1.first.314 to i64
  %elt.offset.330 = sub nsw i64 %t328, %t329  ; index - A'FIRST
  %a.elt.addr.331 = getelementptr inbounds [25 x i8], ptr %a.data.311, i64 %elt.offset.330  ; &A (I) (composite component)
  %t332 = getelementptr i8, ptr %a.elt.addr.331, i64 9  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t332, ptr %key_s11998, i64 8, i1 false)
  br label %L162
L164:
  br label %L162
  ; -- END IF
L162:
  br label %L62
  ; -- alternative #3 body (L65)
L65:
  ; [sparrow-json.adb:452:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t335 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t341 = load i32, ptr %item_s11994
  store i32 %t341, ptr %t340  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat, i8 1, ptr %t340)
  %t342 = load i32, ptr %t340  ; copy-out
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 1048576
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L170, label %L169, !prof !1
L169:
  br label %L52  ; bound check
L170:
  store i32 %t342, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #4 body (L66)
L66:
  ; [sparrow-json.adb:454:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t348 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %t348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr @.bnd2, 1
  %t354 = load i32, ptr %item_s11994
  store i32 %t354, ptr %t353  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.350, i8 2, ptr %t353)
  %t355 = load i32, ptr %t353  ; copy-out
  %t358 = icmp sge i32 %t355, 0
  %t359 = icmp sle i32 %t355, 1048576
  %t360 = and i1 %t358, %t359
  br i1 %t360, label %L172, label %L171, !prof !1
L171:
  br label %L52  ; bound check
L172:
  store i32 %t355, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #5 body (L67)
L67:
  ; [sparrow-json.adb:456:16]
  ; CALL Parse_Literal
  ; apply Parse_Literal (procedure)
  %t361 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.362 = insertvalue {ptr, ptr} undef, ptr %t361, 0
  %fat.363 = insertvalue {ptr, ptr} %fat.data.362, ptr @.bnd3, 1
  %t367 = load i32, ptr %item_s11994
  store i32 %t367, ptr %t366  ; copy-in
  call void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %fat.363, i8 0, ptr %t366)
  %t368 = load i32, ptr %t366  ; copy-out
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 1048576
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L174, label %L173, !prof !1
L173:
  br label %L52  ; bound check
L174:
  store i32 %t368, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #6 body (L68)
L68:
  ; [sparrow-json.adb:458:16]
  ; CALL Parse_Number
  ; apply Parse_Number (procedure)
  %t376 = load i32, ptr %item_s11994
  store i32 %t376, ptr %t375  ; copy-in
  call void @parse_number_s11987(ptr %__parent_frame, ptr %t375)
  %t377 = load i32, ptr %t375  ; copy-out
  %t380 = icmp sge i32 %t377, 0
  %t381 = icmp sle i32 %t377, 1048576
  %t382 = and i1 %t380, %t381
  br i1 %t382, label %L176, label %L175, !prof !1
L175:
  br label %L52  ; bound check
L176:
  store i32 %t377, ptr %item_s11994  ; OUT param copy-back
  br label %L62
  ; -- alternative #7 body (L69)
L69:
  ; [sparrow-json.adb:460:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L62
  ; -- END CASE (L62)
L62:
  ret void
}


; ============================================================
; PROCEDURE Parse_Number (nested)
  ; [sparrow-json.adb:299:7]
; ============================================================
define internal void @parse_number_s11987(ptr %__parent_frame, ptr nonnull noalias nocapture dereferenceable(4) %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %first_s11989 = alloca i32
  %t49 = alloca i32  ; copy-in/copy-out temp
  %t142 = alloca i1  ; membership choices
  %t167 = alloca i1  ; membership choices
  %t232 = alloca [8 x i8]  ; record aggregate
  ; Frame for nested function access
  %t5 = getelementptr i8, ptr %__frame_base, i64 8
  store ptr %__parent_frame, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t6
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  %item_s11988 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.adb:301:10]
  ; CONST First : i32
  %t8 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t9 = load i32, ptr %t8  ; instance discriminant
  %t10 = sext i32 %t9 to i64
  %t11 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t12 = load i32, ptr %t11  ; instance discriminant
  %t13 = sext i32 %t12 to i64
  %t16 = add i64 0, 4
  %t18 = add i64 %t16, 4
  %t20 = add i64 %t18, 16
  %t22 = add i64 %t20, 4
  %t25 = sext i64 1 to i128
  %t26 = sext i64 %t13 to i128
  %t27 = sub i128 %t26, %t25
  %t28 = add i128 %t27, 1
  %t29 = icmp sgt i128 %t25, %t26
  %t30 = select i1 %t29, i128 0, i128 %t28
  %t31 = trunc i128 %t30 to i64
  %t32 = mul i64 1, %t31
  %t33 = add i64 %t22, %t32
  %t34 = getelementptr i8, ptr %__frame.this_s11950, i64 %t33  ; placed field
  %t35 = load i32, ptr %t34  ; .Text_Length
  %t36 = add i32 0, 1
  %t38 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t35, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L179, label %L180, !prof !0
L179:
  br label %L181
L181:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t41)  ; arithmetic overflow
  unreachable
L180:
  %t44 = icmp sge i32 %t39, 1
  %t45 = icmp sle i32 %t39, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L183, label %L182, !prof !1
L182:
  br label %L181  ; bound check
L183:
  store i32 %t39, ptr %first_s11989
  store i1 true, ptr @take_s11990.elab  ; Take body elaborated
  store i1 true, ptr @digits_run_s11991.elab  ; Digits_Run body elaborated
  ; [sparrow-json.adb:317:10]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t50 = load i32, ptr %item_s11988
  store i32 %t50, ptr %t49  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 3, ptr %t49)
  %t51 = load i32, ptr %t49  ; copy-out
  %t54 = icmp sge i32 %t51, 0
  %t55 = icmp sle i32 %t51, 1048576
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L185, label %L184, !prof !1
L184:
  br label %L181  ; bound check
L185:
  store i32 %t51, ptr %item_s11988  ; OUT param copy-back
  ; [sparrow-json.adb:318:10]
  ; IF statement
  ; -- evaluate condition
  %t57 = load i8, ptr %__frame.failed_s11955
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  ; [sparrow-json.adb:319:13]
  ; RETURN from Parse_Number
  ret void
L188:
  br label %L186
  ; -- END IF
L186:
  ; [sparrow-json.adb:322:10]
  ; IF statement
  ; -- evaluate condition
  %t59 = call i8 @current_s11957(ptr %__parent_frame)
  %t60 = add i8 0, 45
  %t61 = icmp eq i8 %t59, %t60
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L190, label %L191  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L190:
  ; [sparrow-json.adb:323:13]
  ; CALL Take
  ; apply Take (procedure)
  call void @take_s11990(ptr %__frame_base)
  br label %L189
L191:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-json.adb:327:10]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t65 = icmp ne i8 %t64, 0
  br label %Lorelse_check195
Lorelse_check195:
  br i1 %t65, label %Lorelse_done194, label %Lorelse_right193
Lorelse_right193:
  %t66 = call i8 @current_s11957(ptr %__parent_frame)
  %t67 = add i8 0, 48
  %t68 = add i8 0, 57
  %t69 = zext i8 %t66 to i32
  %t70 = zext i8 %t67 to i32
  %t71 = zext i8 %t68 to i32
  %t72 = icmp sge i32 %t69, %t70
  %t73 = icmp sle i32 %t69, %t71
  %t74 = and i1 %t72, %t73
  %t75 = xor i1 %t74, 1
  %t76 = zext i1 %t75 to i8
  %t77 = icmp ne i8 %t76, 0
  br label %Lorelse_merge196
Lorelse_merge196:
  br label %Lorelse_done194
Lorelse_done194:
  %t78 = phi i1 [ true, %Lorelse_check195 ], [ %t77, %Lorelse_merge196 ]
  %t79 = zext i1 %t78 to i8
  %t80 = icmp ne i8 %t79, 0
  br i1 %t80, label %L197, label %L198  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L197:
  ; [sparrow-json.adb:328:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:329:13]
  ; RETURN from Parse_Number
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:330:10]
L198:
  %t83 = call i8 @current_s11957(ptr %__parent_frame)
  %t84 = add i8 0, 48
  %t85 = icmp eq i8 %t83, %t84
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br i1 %t87, label %L199, label %L200  ; ELSIF cond
L199:
  ; [sparrow-json.adb:331:13]
  ; CALL Take
  ; apply Take (procedure)
  call void @take_s11990(ptr %__frame_base)
  br label %L192
L200:
  ; -- ELSE branch
  ; [sparrow-json.adb:333:13]
  ; CALL Digits_Run
  ; apply Digits_Run (procedure)
  call void @digits_run_s11991(ptr %__frame_base)
  br label %L192
  ; -- END IF
L192:
  ; [sparrow-json.adb:336:10]
  ; IF statement
  ; -- evaluate condition
  %t88 = load i8, ptr %__frame.failed_s11955
  %t90 = icmp ne i8 %t88, 0
  %t91 = xor i1 %t90, 1
  %t89 = zext i1 %t91 to i8
  %t92 = icmp ne i8 %t89, 0
  br label %Landthen_check204
Landthen_check204:
  br i1 %t92, label %Landthen_right202, label %Landthen_done203
Landthen_right202:
  %t93 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t95 = icmp ne i8 %t93, 0
  %t96 = xor i1 %t95, 1
  %t94 = zext i1 %t96 to i8
  %t97 = icmp ne i8 %t94, 0
  br label %Landthen_merge205
Landthen_merge205:
  br label %Landthen_done203
Landthen_done203:
  %t98 = phi i1 [ false, %Landthen_check204 ], [ %t97, %Landthen_merge205 ]
  %t99 = zext i1 %t98 to i8
  %t100 = icmp ne i8 %t99, 0
  br label %Landthen_check208
Landthen_check208:
  br i1 %t100, label %Landthen_right206, label %Landthen_done207
Landthen_right206:
  %t101 = call i8 @current_s11957(ptr %__parent_frame)
  %t102 = add i8 0, 46
  %t103 = icmp eq i8 %t101, %t102
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Landthen_merge209
Landthen_merge209:
  br label %Landthen_done207
Landthen_done207:
  %t106 = phi i1 [ false, %Landthen_check208 ], [ %t105, %Landthen_merge209 ]
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L210, label %L211  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L210:
  ; [sparrow-json.adb:337:13]
  ; CALL Take
  ; apply Take (procedure)
  call void @take_s11990(ptr %__frame_base)
  ; [sparrow-json.adb:338:13]
  ; IF statement
  ; -- evaluate condition
  %t109 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t110 = icmp ne i8 %t109, 0
  br label %Lorelse_check215
Lorelse_check215:
  br i1 %t110, label %Lorelse_done214, label %Lorelse_right213
Lorelse_right213:
  %t111 = call i8 @current_s11957(ptr %__parent_frame)
  %t112 = add i8 0, 48
  %t113 = add i8 0, 57
  %t114 = zext i8 %t111 to i32
  %t115 = zext i8 %t112 to i32
  %t116 = zext i8 %t113 to i32
  %t117 = icmp sge i32 %t114, %t115
  %t118 = icmp sle i32 %t114, %t116
  %t119 = and i1 %t117, %t118
  %t120 = xor i1 %t119, 1
  %t121 = zext i1 %t120 to i8
  %t122 = icmp ne i8 %t121, 0
  br label %Lorelse_merge216
Lorelse_merge216:
  br label %Lorelse_done214
Lorelse_done214:
  %t123 = phi i1 [ true, %Lorelse_check215 ], [ %t122, %Lorelse_merge216 ]
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br i1 %t125, label %L217, label %L218  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L217:
  ; [sparrow-json.adb:339:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:340:16]
  ; RETURN from Parse_Number
  ret void
L218:
  br label %L212
  ; -- END IF
L212:
  ; [sparrow-json.adb:342:13]
  ; CALL Digits_Run
  ; apply Digits_Run (procedure)
  call void @digits_run_s11991(ptr %__frame_base)
  br label %L201
L211:
  br label %L201
  ; -- END IF
L201:
  ; [sparrow-json.adb:345:10]
  ; IF statement
  ; -- evaluate condition
  %t128 = load i8, ptr %__frame.failed_s11955
  %t130 = icmp ne i8 %t128, 0
  %t131 = xor i1 %t130, 1
  %t129 = zext i1 %t131 to i8
  %t132 = icmp ne i8 %t129, 0
  br label %Landthen_check222
Landthen_check222:
  br i1 %t132, label %Landthen_right220, label %Landthen_done221
Landthen_right220:
  %t133 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t135 = icmp ne i8 %t133, 0
  %t136 = xor i1 %t135, 1
  %t134 = zext i1 %t136 to i8
  %t137 = icmp ne i8 %t134, 0
  br label %Landthen_merge223
Landthen_merge223:
  br label %Landthen_done221
Landthen_done221:
  %t138 = phi i1 [ false, %Landthen_check222 ], [ %t137, %Landthen_merge223 ]
  %t139 = zext i1 %t138 to i8
  %t140 = icmp ne i8 %t139, 0
  br label %Landthen_check226
Landthen_check226:
  br i1 %t140, label %Landthen_right224, label %Landthen_done225
Landthen_right224:
  %t141 = call i8 @current_s11957(ptr %__parent_frame)
  store i1 true, ptr %t142
  %t143 = add i8 0, 101
  %t144 = icmp eq i8 %t141, %t143
  %t145 = xor i1 %t144, 1
  %t146 = load i1, ptr %t142
  %t147 = and i1 %t146, %t145
  store i1 %t147, ptr %t142
  %t148 = load i1, ptr %t142
  br i1 %t148, label %L228, label %L227  ; try the next choice while none has matched
L228:
  %t149 = add i8 0, 69
  %t150 = icmp eq i8 %t141, %t149
  %t151 = xor i1 %t150, 1
  %t152 = load i1, ptr %t142
  %t153 = and i1 %t152, %t151
  store i1 %t153, ptr %t142
  br label %L227
L227:
  %t154 = load i1, ptr %t142
  %t155 = xor i1 %t154, 1
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br label %Landthen_merge229
Landthen_merge229:
  br label %Landthen_done225
Landthen_done225:
  %t158 = phi i1 [ false, %Landthen_check226 ], [ %t157, %Landthen_merge229 ]
  %t159 = zext i1 %t158 to i8
  %t160 = icmp ne i8 %t159, 0
  br i1 %t160, label %L230, label %L231  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L230:
  ; [sparrow-json.adb:346:13]
  ; CALL Take
  ; apply Take (procedure)
  call void @take_s11990(ptr %__frame_base)
  ; [sparrow-json.adb:347:13]
  ; IF statement
  ; -- evaluate condition
  %t161 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t163 = icmp ne i8 %t161, 0
  %t164 = xor i1 %t163, 1
  %t162 = zext i1 %t164 to i8
  %t165 = icmp ne i8 %t162, 0
  br label %Landthen_check235
Landthen_check235:
  br i1 %t165, label %Landthen_right233, label %Landthen_done234
Landthen_right233:
  %t166 = call i8 @current_s11957(ptr %__parent_frame)
  store i1 true, ptr %t167
  %t168 = add i8 0, 43
  %t169 = icmp eq i8 %t166, %t168
  %t170 = xor i1 %t169, 1
  %t171 = load i1, ptr %t167
  %t172 = and i1 %t171, %t170
  store i1 %t172, ptr %t167
  %t173 = load i1, ptr %t167
  br i1 %t173, label %L237, label %L236  ; try the next choice while none has matched
L237:
  %t174 = add i8 0, 45
  %t175 = icmp eq i8 %t166, %t174
  %t176 = xor i1 %t175, 1
  %t177 = load i1, ptr %t167
  %t178 = and i1 %t177, %t176
  store i1 %t178, ptr %t167
  br label %L236
L236:
  %t179 = load i1, ptr %t167
  %t180 = xor i1 %t179, 1
  %t181 = zext i1 %t180 to i8
  %t182 = icmp ne i8 %t181, 0
  br label %Landthen_merge238
Landthen_merge238:
  br label %Landthen_done234
Landthen_done234:
  %t183 = phi i1 [ false, %Landthen_check235 ], [ %t182, %Landthen_merge238 ]
  %t184 = zext i1 %t183 to i8
  %t185 = icmp ne i8 %t184, 0
  br i1 %t185, label %L239, label %L240  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L239:
  ; [sparrow-json.adb:348:16]
  ; CALL Take
  ; apply Take (procedure)
  call void @take_s11990(ptr %__frame_base)
  br label %L232
L240:
  br label %L232
  ; -- END IF
L232:
  ; [sparrow-json.adb:350:13]
  ; IF statement
  ; -- evaluate condition
  %t186 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t187 = icmp ne i8 %t186, 0
  br label %Lorelse_check244
Lorelse_check244:
  br i1 %t187, label %Lorelse_done243, label %Lorelse_right242
Lorelse_right242:
  %t188 = call i8 @current_s11957(ptr %__parent_frame)
  %t189 = add i8 0, 48
  %t190 = add i8 0, 57
  %t191 = zext i8 %t188 to i32
  %t192 = zext i8 %t189 to i32
  %t193 = zext i8 %t190 to i32
  %t194 = icmp sge i32 %t191, %t192
  %t195 = icmp sle i32 %t191, %t193
  %t196 = and i1 %t194, %t195
  %t197 = xor i1 %t196, 1
  %t198 = zext i1 %t197 to i8
  %t199 = icmp ne i8 %t198, 0
  br label %Lorelse_merge245
Lorelse_merge245:
  br label %Lorelse_done243
Lorelse_done243:
  %t200 = phi i1 [ true, %Lorelse_check244 ], [ %t199, %Lorelse_merge245 ]
  %t201 = zext i1 %t200 to i8
  %t202 = icmp ne i8 %t201, 0
  br i1 %t202, label %L246, label %L247  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L246:
  ; [sparrow-json.adb:351:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:352:16]
  ; RETURN from Parse_Number
  ret void
L247:
  br label %L241
  ; -- END IF
L241:
  ; [sparrow-json.adb:354:13]
  ; CALL Digits_Run
  ; apply Digits_Run (procedure)
  call void @digits_run_s11991(ptr %__frame_base)
  br label %L219
L231:
  br label %L219
  ; -- END IF
L219:
  ; [sparrow-json.adb:357:10]
  ; IF statement
  ; -- evaluate condition
  %t205 = load i8, ptr %__frame.failed_s11955
  %t206 = icmp ne i8 %t205, 0
  br i1 %t206, label %L249, label %L250  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L249:
  ; [sparrow-json.adb:358:13]
  ; RETURN from Parse_Number
  ret void
L250:
  br label %L248
  ; -- END IF
L248:
  ; [sparrow-json.adb:361:10]
  ; ASSIGN .Value :=
  %t208 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t209 = load {ptr, ptr}, ptr %t208  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t209, 0
  %a.bounds = extractvalue {ptr, ptr} %t209, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t216 = icmp eq ptr %a.data, null
  br i1 %t216, label %L251, label %L252, !prof !0
L251:
  br label %L181  ; access check (null dereference)
L252:
  %t217 = load i32, ptr %item_s11988
  %a.last = sext i32 %t217 to i64
  %t219 = sext i32 %a1.first to i64
  %t220 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t219  ; index - first
  %t222 = sub i64 %t220, %t219
  %t223 = add i64 %t222, 1
  %t224 = icmp slt i64 %t223, 1
  %index.room = select i1 %t224, i64 0, i64 %t223  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L253, label %L254, !prof !0
L253:
  br label %L181  ; index check failed
L254:
  %t227 = sext i32 %t217 to i64
  %t228 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t227, %t228  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t231 = getelementptr i8, ptr %a.elt.addr, i64 9  ; field
  %t233 = getelementptr i8, ptr %t232, i64 0  ; field
  %t234 = load i32, ptr %first_s11989, !range !10
  store i32 %t234, ptr %t233
  %t235 = getelementptr i8, ptr %t232, i64 4  ; field
  %t237 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t238 = load i32, ptr %t237  ; instance discriminant
  %t239 = sext i32 %t238 to i64
  %t240 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t241 = load i32, ptr %t240  ; instance discriminant
  %t242 = sext i32 %t241 to i64
  %t245 = add i64 0, 4
  %t247 = add i64 %t245, 4
  %t249 = add i64 %t247, 16
  %t251 = add i64 %t249, 4
  %t254 = sext i64 1 to i128
  %t255 = sext i64 %t242 to i128
  %t256 = sub i128 %t255, %t254
  %t257 = add i128 %t256, 1
  %t258 = icmp sgt i128 %t254, %t255
  %t259 = select i1 %t258, i128 0, i128 %t257
  %t260 = trunc i128 %t259 to i64
  %t261 = mul i64 1, %t260
  %t262 = add i64 %t251, %t261
  %t263 = getelementptr i8, ptr %__frame.this_s11950, i64 %t262  ; placed field
  %t264 = load i32, ptr %t263  ; .Text_Length
  store i32 %t264, ptr %t235
  call void @llvm.memmove.p0.p0.i64(ptr %t231, ptr %t232, i64 8, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Digits_Run (nested)
  ; [sparrow-json.adb:310:10]
; ============================================================
define internal void @digits_run_s11991(ptr %__parent_frame) {
entry:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 8  ; static chain slot
  %t6 = load ptr, ptr %t5
  %__frame.failed_s11955 = getelementptr i8, ptr %t6, i64 44
  ; [sparrow-json.adb:312:13]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L257
  ; -- loop header (L257)
L257:
  ; -- WHILE condition
  %t8 = load i8, ptr %__frame.failed_s11955
  %t10 = icmp ne i8 %t8, 0
  %t11 = xor i1 %t10, 1
  %t9 = zext i1 %t11 to i8
  %t12 = icmp ne i8 %t9, 0
  br label %Landthen_check262
Landthen_check262:
  br i1 %t12, label %Landthen_right260, label %Landthen_done261
Landthen_right260:
  %t13 = getelementptr i8, ptr %__parent_frame, i64 8
  %t14 = load ptr, ptr %t13
  %t15 = call i8 @at_end_s11956(ptr %t14)
  %t17 = icmp ne i8 %t15, 0
  %t18 = xor i1 %t17, 1
  %t16 = zext i1 %t18 to i8
  %t19 = icmp ne i8 %t16, 0
  br label %Landthen_merge263
Landthen_merge263:
  br label %Landthen_done261
Landthen_done261:
  %t20 = phi i1 [ false, %Landthen_check262 ], [ %t19, %Landthen_merge263 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check266
Landthen_check266:
  br i1 %t22, label %Landthen_right264, label %Landthen_done265
Landthen_right264:
  %t23 = getelementptr i8, ptr %__parent_frame, i64 8
  %t24 = load ptr, ptr %t23
  %t25 = call i8 @current_s11957(ptr %t24)
  %t26 = add i8 0, 48
  %t27 = add i8 0, 57
  %t28 = zext i8 %t25 to i32
  %t29 = zext i8 %t26 to i32
  %t30 = zext i8 %t27 to i32
  %t31 = icmp sge i32 %t28, %t29
  %t32 = icmp sle i32 %t28, %t30
  %t33 = and i1 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Landthen_merge267
Landthen_merge267:
  br label %Landthen_done265
Landthen_done265:
  %t36 = phi i1 [ false, %Landthen_check266 ], [ %t35, %Landthen_merge267 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L258, label %L259  ; WHILE cond -> body/exit
  ; -- loop body (L258)
L258:
  ; [sparrow-json.adb:313:16]
  ; CALL Take
  ; apply Take (procedure)
  call void @take_s11990(ptr %__parent_frame)
  ; -- back to loop header
  br label %L257
  ; -- END LOOP (L259)
L259:
  ret void
}


; ============================================================
; PROCEDURE Take (nested)
  ; [sparrow-json.adb:304:10]
; ============================================================
define internal void @take_s11990(ptr %__parent_frame) {
entry:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 8  ; static chain slot
  %t6 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %t6, i64 40
  ; [sparrow-json.adb:306:13]
  ; CALL Put
  ; apply Put (procedure)
  %t7 = getelementptr i8, ptr %__parent_frame, i64 8
  %t8 = load ptr, ptr %t7
  %t9 = call i8 @current_s11957(ptr %t8)
  %t12 = zext i8 %t9 to i32
  %t13 = icmp sge i32 %t12, 0
  %t14 = icmp sle i32 %t12, 255
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L271, label %L270, !prof !1
L270:
  br label %L272
L272:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; bound check
  unreachable
L271:
  %t17 = getelementptr i8, ptr %__parent_frame, i64 8
  %t18 = load ptr, ptr %t17
  call void @put_s11962(ptr %t18, i8 %t9)
  ; [sparrow-json.adb:307:13]
  ; ASSIGN Next :=
  %t19 = load i32, ptr %__frame.next_s11954
  %t20 = add i32 0, 1
  %t22 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t19, i32 %t20)
  %t23 = extractvalue {i32, i1} %t22, 0
  %t24 = extractvalue {i32, i1} %t22, 1
  br i1 %t24, label %L273, label %L274, !prof !0
L273:
  br label %L272  ; arithmetic overflow
L274:
  %t28 = icmp sge i32 %t23, 1
  %t29 = icmp sle i32 %t23, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L276, label %L275, !prof !1
L275:
  br label %L272  ; bound check
L276:
  store i32 %t23, ptr %__frame.next_s11954  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Parse_Literal (nested)
  ; [sparrow-json.adb:283:7]
; ============================================================
define internal void @parse_literal_s11983(ptr %__parent_frame, {ptr, ptr} %p0, i8 %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2) {
entry:
  %word_s11984 = alloca {ptr, ptr}
  %of_kind_s11985 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t119 = alloca i1  ; whether the elements agree
  %t162 = alloca i32  ; copy-in/copy-out temp
  %__frame.source_s11951 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store {ptr, ptr} %p0, ptr %word_s11984
  store i8 %p1, ptr %of_kind_s11985
  %item_s11986 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-json.adb:285:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11986  ; assignment
  ; [sparrow-json.adb:286:10]
  ; IF statement
  ; -- evaluate condition
  %t8 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = load i32, ptr %__frame.next_s11954
  %t14 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last, i32 %t12)
  %t15 = extractvalue {i32, i1} %t14, 0
  %t16 = extractvalue {i32, i1} %t14, 1
  br i1 %t16, label %L280, label %L281, !prof !0
L280:
  br label %L282
L282:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; arithmetic overflow
  unreachable
L281:
  %t18 = add i32 0, 1
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t15, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L283, label %L284, !prof !0
L283:
  br label %L282  ; arithmetic overflow
L284:
  %t24 = load {ptr, ptr}, ptr %word_s11984
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t37 = sext i32 %t21 to i64
  %t36 = icmp slt i64 %t37, %t35
  %t38 = zext i1 %t36 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Lorelse_check287
Lorelse_check287:
  br i1 %t39, label %Lorelse_done286, label %Lorelse_right285
Lorelse_right285:
  ; apply Source (symbol)
  %t40 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.data = extractvalue {ptr, ptr} %t40, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t47 = load i32, ptr %__frame.next_s11954
  %t48 = load i32, ptr %__frame.next_s11954
  %t50 = load {ptr, ptr}, ptr %word_s11984
  %a.bounds.51 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 0
  %a1.first.53 = load i32, ptr %a1.first.addr.52
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.51, i32 1
  %a1.last.55 = load i32, ptr %a1.last.addr.54
  %t56 = sext i32 %a1.first.53 to i64
  %t57 = sext i32 %a1.last.55 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = add i32 0, 1
  %t64 = sext i32 %t62 to i64
  %t65 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t61, i64 %t64)
  %t66 = extractvalue {i64, i1} %t65, 0
  %t67 = extractvalue {i64, i1} %t65, 1
  br i1 %t67, label %L288, label %L289, !prof !0
L288:
  br label %L282  ; arithmetic overflow
L289:
  %t69 = sext i32 %t48 to i64
  %t70 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t69, i64 %t66)
  %t71 = extractvalue {i64, i1} %t70, 0
  %t72 = extractvalue {i64, i1} %t70, 1
  br i1 %t72, label %L290, label %L291, !prof !0
L290:
  br label %L282  ; arithmetic overflow
L291:
  %t73 = trunc i64 %t71 to i32
  %t74 = icmp slt i32 %t47, %a1.first.44
  %t75 = icmp sgt i32 %t47, %a1.last.46
  %t76 = or i1 %t74, %t75
  %t77 = icmp slt i32 %t73, %a1.first.44
  %t78 = or i1 %t76, %t77
  %t79 = icmp sgt i32 %t73, %a1.last.46
  %t80 = or i1 %t78, %t79
  %t81 = icmp sle i32 %t47, %t73
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L292, label %L293, !prof !0
L292:
  br label %L282  ; slice bound outside array
L293:
  %t83 = sub i32 %t47, %a1.first.44
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t83  ; &A (slice'FIRST)
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t47, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t73, ptr %a1.last.addr.87
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t90 = load {ptr, ptr}, ptr %word_s11984
  %a.bounds.91 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.92 = getelementptr inbounds i32, ptr %a.bounds.91, i32 0
  %a1.first.93 = load i32, ptr %a1.first.addr.92
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.91, i32 1
  %a1.last.95 = load i32, ptr %a1.last.addr.94
  %t96 = sext i32 %a1.first.93 to i64
  %t97 = sext i32 %a1.last.95 to i64
  %t98 = sub i64 %t97, %t96
  %t99 = add i64 %t98, 1
  %t100 = icmp sgt i64 %t96, %t97
  %t101 = select i1 %t100, i64 0, i64 %t99
  %a.bounds.102 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = sext i32 %a1.first.104 to i64
  %t108 = sext i32 %a1.last.106 to i64
  %t109 = sub i64 %t108, %t107
  %t110 = add i64 %t109, 1
  %t111 = icmp sgt i64 %t107, %t108
  %t112 = select i1 %t111, i64 0, i64 %t110
  %t113 = icmp eq i64 %t101, %t112
  %a.data.114 = extractvalue {ptr, ptr} %fat, 0
  %a.data.115 = extractvalue {ptr, ptr} %t90, 0
  %t116 = icmp eq i64 %t101, 0
  %t117 = icmp eq i64 %t112, 0
  %t118 = and i1 %t116, %t117
  store i1 %t113, ptr %t119
  br i1 %t113, label %L294, label %L295
L294:
  %t120 = call i32 @memcmp (ptr %a.data.114, ptr %a.data.115, i64 %t101)
  %t121 = icmp eq i32 %t120, 0
  store i1 %t121, ptr %t119
  br label %L295
L295:
  %t122 = load i1, ptr %t119
  %t123 = or i1 %t118, %t122
  %t124 = xor i1 %t123, 1
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br label %Lorelse_merge296
Lorelse_merge296:
  br label %Lorelse_done286
Lorelse_done286:
  %t127 = phi i1 [ true, %Lorelse_check287 ], [ %t126, %Lorelse_merge296 ]
  %t128 = zext i1 %t127 to i8
  %t129 = icmp ne i8 %t128, 0
  br i1 %t129, label %L297, label %L298  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L297:
  ; [sparrow-json.adb:287:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:288:13]
  ; RETURN from Parse_Literal
  ret void
L298:
  br label %L279
  ; -- END IF
L279:
  ; [sparrow-json.adb:291:10]
  ; ASSIGN Next :=
  %t132 = load i32, ptr %__frame.next_s11954
  %t134 = load {ptr, ptr}, ptr %word_s11984
  %a.bounds.135 = extractvalue {ptr, ptr} %t134, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t140 = sext i32 %a1.first.137 to i64
  %t141 = sext i32 %a1.last.139 to i64
  %t142 = sub i64 %t141, %t140
  %t143 = add i64 %t142, 1
  %t144 = icmp sgt i64 %t140, %t141
  %t145 = select i1 %t144, i64 0, i64 %t143
  %t147 = sext i32 %t132 to i64
  %t148 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t147, i64 %t145)
  %t149 = extractvalue {i64, i1} %t148, 0
  %t150 = extractvalue {i64, i1} %t148, 1
  br i1 %t150, label %L299, label %L300, !prof !0
L299:
  br label %L282  ; arithmetic overflow
L300:
  %t154 = sext i32 1 to i64
  %t155 = sext i32 2147483647 to i64
  %t156 = icmp sge i64 %t149, %t154
  %t157 = icmp sle i64 %t149, %t155
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L302, label %L301, !prof !1
L301:
  br label %L282  ; bound check
L302:
  %t159 = trunc i64 %t149 to i32
  store i32 %t159, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:292:10]
  ; CALL New_Node
  ; apply New_Node (procedure)
  %t160 = load i8, ptr %of_kind_s11985, !range !11
  %t163 = load i32, ptr %item_s11986
  store i32 %t163, ptr %t162  ; copy-in
  call void @new_node_s11980(ptr %__parent_frame, i8 %t160, ptr %t162)
  %t164 = load i32, ptr %t162  ; copy-out
  %t167 = icmp sge i32 %t164, 0
  %t168 = icmp sle i32 %t164, 1048576
  %t169 = and i1 %t167, %t168
  br i1 %t169, label %L304, label %L303, !prof !1
L303:
  br label %L282  ; bound check
L304:
  store i32 %t164, ptr %item_s11986  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE New_Node (nested)
  ; [sparrow-json.adb:266:7]
; ============================================================
define internal void @new_node_s11980(ptr %__parent_frame, i8 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) {
entry:
  %of_kind_s11981 = alloca i8
  %t59 = alloca [25 x i8]  ; record aggregate
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i8 %p0, ptr %of_kind_s11981
  %item_s11982 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:268:10]
  ; ASSIGN Item :=
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 0, ptr %item_s11982  ; assignment
  ; [sparrow-json.adb:269:10]
  ; IF statement
  ; -- evaluate condition
  %t9 = getelementptr i8, ptr %__frame.this_s11950, i64 28  ; field
  %t10 = load i32, ptr %t9  ; .Node_Total
  %t12 = getelementptr i8, ptr %__frame.this_s11950, i64 0  ; field
  %t13 = load i32, ptr %t12  ; .Node_Capacity
  %t14 = icmp sge i32 %t10, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L308, label %L309  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L308:
  ; [sparrow-json.adb:270:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:271:13]
  ; RETURN from New_Node
  ret void
L309:
  br label %L307
  ; -- END IF
L307:
  ; [sparrow-json.adb:274:10]
  ; ASSIGN .Node_Total :=
  %t20 = getelementptr i8, ptr %__frame.this_s11950, i64 28  ; field
  %t22 = getelementptr i8, ptr %__frame.this_s11950, i64 28  ; field
  %t23 = load i32, ptr %t22  ; .Node_Total
  %t24 = add i32 0, 1
  %t26 = add nsw i32 %t23, %t24  ; wrapping here is erroneous or impossible
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 1048576
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L311, label %L310, !prof !1
L310:
  br label %L312
L312:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; bound check
  unreachable
L311:
  store i32 %t26, ptr %t20  ; assignment
  ; [sparrow-json.adb:275:10]
  ; ASSIGN indexed/slice :=
  %t34 = getelementptr i8, ptr %__frame.this_s11950, i64 12  ; field
  %t35 = load {ptr, ptr}, ptr %t34  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t35, 0
  %a.bounds = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t42 = icmp eq ptr %a.data, null
  br i1 %t42, label %L313, label %L314, !prof !0
L313:
  br label %L312  ; access check (null dereference)
L314:
  %t44 = getelementptr i8, ptr %__frame.this_s11950, i64 28  ; field
  %t45 = load i32, ptr %t44  ; .Node_Total
  %a.last = sext i32 %t45 to i64
  %t47 = sext i32 %a1.first to i64
  %t48 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t47  ; index - first
  %t50 = sub i64 %t48, %t47
  %t51 = add i64 %t50, 1
  %t52 = icmp slt i64 %t51, 1
  %index.room = select i1 %t52, i64 0, i64 %t51  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L315, label %L316, !prof !0
L315:
  br label %L312  ; index check failed
L316:
  %t55 = sext i32 %t45 to i64
  %t56 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t55, %t56  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t60 = getelementptr i8, ptr %t59, i64 0  ; field
  %t61 = load i8, ptr %of_kind_s11981, !range !11
  store i8 %t61, ptr %t60
  %t62 = getelementptr i8, ptr %t59, i64 1  ; Key
  %t63 = add i32 0, 1
  %t66 = icmp sge i32 %t63, 1
  %t67 = icmp sle i32 %t63, 2147483647
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L318, label %L317, !prof !1
L317:
  br label %L312  ; bound check
L318:
  %t69 = getelementptr i8, ptr %t62, i64 0  ; First default
  store i32 %t63, ptr %t69
  %t70 = add i32 0, 0
  %t73 = icmp sge i32 %t70, 0
  %t74 = icmp sle i32 %t70, 2147483647
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L320, label %L319, !prof !1
L319:
  br label %L312  ; bound check
L320:
  %t76 = getelementptr i8, ptr %t62, i64 4  ; Last default
  store i32 %t70, ptr %t76
  %t77 = getelementptr i8, ptr %t59, i64 9  ; Value
  %t78 = add i32 0, 1
  %t81 = icmp sge i32 %t78, 1
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L322, label %L321, !prof !1
L321:
  br label %L312  ; bound check
L322:
  %t84 = getelementptr i8, ptr %t77, i64 0  ; First default
  store i32 %t78, ptr %t84
  %t85 = add i32 0, 0
  %t88 = icmp sge i32 %t85, 0
  %t89 = icmp sle i32 %t85, 2147483647
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L324, label %L323, !prof !1
L323:
  br label %L312  ; bound check
L324:
  %t91 = getelementptr i8, ptr %t77, i64 4  ; Last default
  store i32 %t85, ptr %t91
  %t92 = getelementptr i8, ptr %t59, i64 17  ; field
  store i32 0, ptr %t92
  %t94 = getelementptr i8, ptr %t59, i64 21  ; field
  store i32 0, ptr %t94
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %t59, i64 25, i1 false)
  ; [sparrow-json.adb:276:10]
  ; ASSIGN Item :=
  %t98 = getelementptr i8, ptr %__frame.this_s11950, i64 28  ; field
  %t99 = load i32, ptr %t98  ; .Node_Total
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t99, ptr %item_s11982  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Parse_String (nested)
  ; [sparrow-json.adb:203:7]
; ============================================================
define internal void @parse_string_s11976(ptr %__parent_frame, ptr nonnull noalias nocapture dereferenceable(8) %p0) {
entry:
  %first_s11978 = alloca i32
  %t47 = alloca [8 x i8]  ; record aggregate
  %escaped_s11979 = alloca i8, align 2
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.235 = alloca [2 x i32]  ; bounds for 1 dims
  %t248 = alloca [8 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L326, label %L325, !prof !1  ; stack extent probe
L325:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L326
L326:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  %result_s11977 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.adb:205:10]
  ; CONST First : i32
  %t7 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t8 = load i32, ptr %t7  ; instance discriminant
  %t9 = sext i32 %t8 to i64
  %t10 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t11 = load i32, ptr %t10  ; instance discriminant
  %t12 = sext i32 %t11 to i64
  %t15 = add i64 0, 4
  %t17 = add i64 %t15, 4
  %t19 = add i64 %t17, 16
  %t21 = add i64 %t19, 4
  %t24 = sext i64 1 to i128
  %t25 = sext i64 %t12 to i128
  %t26 = sub i128 %t25, %t24
  %t27 = add i128 %t26, 1
  %t28 = icmp sgt i128 %t24, %t25
  %t29 = select i1 %t28, i128 0, i128 %t27
  %t30 = trunc i128 %t29 to i64
  %t31 = mul i64 1, %t30
  %t32 = add i64 %t21, %t31
  %t33 = getelementptr i8, ptr %__frame.this_s11950, i64 %t32  ; placed field
  %t34 = load i32, ptr %t33  ; .Text_Length
  %t35 = add i32 0, 1
  %t37 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t34, i32 %t35)
  %t38 = extractvalue {i32, i1} %t37, 0
  %t39 = extractvalue {i32, i1} %t37, 1
  br i1 %t39, label %L327, label %L328, !prof !0
L327:
  br label %L329
L329:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; arithmetic overflow
  unreachable
L328:
  %t43 = icmp sge i32 %t38, 1
  %t44 = icmp sle i32 %t38, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L331, label %L330, !prof !1
L330:
  br label %L329  ; bound check
L331:
  store i32 %t38, ptr %first_s11978
  ; [sparrow-json.adb:207:10]
  ; ASSIGN Result :=
  %t48 = getelementptr i8, ptr %t47, i64 0  ; field
  %t49 = load i32, ptr %first_s11978, !range !10
  store i32 %t49, ptr %t48
  %t50 = getelementptr i8, ptr %t47, i64 4  ; field
  %t51 = load i32, ptr %first_s11978, !range !10
  %t52 = add i32 0, 1
  %t54 = sub nsw i32 %t51, %t52  ; wrapping here is erroneous or impossible
  store i32 %t54, ptr %t50
  call void @llvm.memmove.p0.p0.i64(ptr %result_s11977, ptr %t47, i64 8, i1 false)
  ; [sparrow-json.adb:208:10]
  ; CALL Expect
  ; apply Expect (procedure)
  %t56 = add i8 0, 34
  %t59 = zext i8 %t56 to i32
  %t60 = icmp sge i32 %t59, 0
  %t61 = icmp sle i32 %t59, 255
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L333, label %L332, !prof !1
L332:
  br label %L329  ; bound check
L333:
  call void @expect_s11959(ptr %__parent_frame, i8 %t56)
  ; [sparrow-json.adb:210:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L334
  ; -- loop header (L334)
L334:
  br label %L335
  ; -- loop body (L335)
L335:
  ; [sparrow-json.adb:212:13]
  ; IF statement
  ; -- evaluate condition
  %t64 = load i8, ptr %__frame.failed_s11955
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L338, label %L339  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L338:
  ; [sparrow-json.adb:213:16]
  ; RETURN from Parse_String
  ret void

  ; -- ELSIF #1
  ; [sparrow-json.adb:214:13]
L339:
  %t66 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L340, label %L341  ; ELSIF cond
L340:
  ; [sparrow-json.adb:215:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:216:16]
  ; RETURN from Parse_String
  ret void
L341:
  br label %L337
  ; -- END IF
L337:
  ; [sparrow-json.adb:219:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t70 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 4 alternative(s): 34 switch entry(s), 0 range compare(s)
  switch i8 %t70, label %L346 [ i8 34, label %L343 i8 92, label %L344 i8 0, label %L345 i8 1, label %L345 i8 2, label %L345 i8 3, label %L345 i8 4, label %L345 i8 5, label %L345 i8 6, label %L345 i8 7, label %L345 i8 8, label %L345 i8 9, label %L345 i8 10, label %L345 i8 11, label %L345 i8 12, label %L345 i8 13, label %L345 i8 14, label %L345 i8 15, label %L345 i8 16, label %L345 i8 17, label %L345 i8 18, label %L345 i8 19, label %L345 i8 20, label %L345 i8 21, label %L345 i8 22, label %L345 i8 23, label %L345 i8 24, label %L345 i8 25, label %L345 i8 26, label %L345 i8 27, label %L345 i8 28, label %L345 i8 29, label %L345 i8 30, label %L345 i8 31, label %L345 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L343)
L343:
  ; [sparrow-json.adb:221:19]
  ; ASSIGN Next :=
  %t71 = load i32, ptr %__frame.next_s11954
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L347, label %L348, !prof !0
L347:
  br label %L329  ; arithmetic overflow
L348:
  %t80 = icmp sge i32 %t75, 1
  %t81 = icmp sle i32 %t75, 2147483647
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L350, label %L349, !prof !1
L349:
  br label %L329  ; bound check
L350:
  store i32 %t75, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:222:19]
  ; EXIT (innermost loop)
  br label %L336  ; unconditional exit
  ; -- alternative #2 body (L344)
L344:
  ; [sparrow-json.adb:224:19]
  ; ASSIGN Next :=
  %t83 = load i32, ptr %__frame.next_s11954
  %t84 = add i32 0, 1
  %t86 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t83, i32 %t84)
  %t87 = extractvalue {i32, i1} %t86, 0
  %t88 = extractvalue {i32, i1} %t86, 1
  br i1 %t88, label %L351, label %L352, !prof !0
L351:
  br label %L329  ; arithmetic overflow
L352:
  %t92 = icmp sge i32 %t87, 1
  %t93 = icmp sle i32 %t87, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L354, label %L353, !prof !1
L353:
  br label %L329  ; bound check
L354:
  store i32 %t87, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:225:19]
  ; IF statement
  ; -- evaluate condition
  %t95 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t96 = icmp ne i8 %t95, 0
  br i1 %t96, label %L356, label %L357  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L356:
  ; [sparrow-json.adb:226:22]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:227:22]
  ; RETURN from Parse_String
  ret void
L357:
  br label %L355
  ; -- END IF
L355:
  ; [sparrow-json.adb:230:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-json.adb:231:22]
  ; CONST Escaped : i8
  %t99 = call i8 @current_s11957(ptr %__parent_frame)
  ; bound check omitted: the operands confine the value to Char
  store i8 %t99, ptr %escaped_s11979
  ; [sparrow-json.adb:233:22]
  ; ASSIGN Next :=
  %t100 = load i32, ptr %__frame.next_s11954
  %t101 = add i32 0, 1
  %t103 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t100, i32 %t101)
  %t104 = extractvalue {i32, i1} %t103, 0
  %t105 = extractvalue {i32, i1} %t103, 1
  br i1 %t105, label %L358, label %L359, !prof !0
L358:
  br label %L329  ; arithmetic overflow
L359:
  %t109 = icmp sge i32 %t104, 1
  %t110 = icmp sle i32 %t104, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L361, label %L360, !prof !1
L360:
  br label %L329  ; bound check
L361:
  store i32 %t104, ptr %__frame.next_s11954  ; assignment
  ; [sparrow-json.adb:234:22]
  ; CASE statement
  ; -- evaluate selector expression
  %t112 = load i8, ptr %escaped_s11979
  ; -- dispatch 8 alternative(s): 9 switch entry(s), 0 range compare(s)
  switch i8 %t112, label %L370 [ i8 34, label %L363 i8 92, label %L363 i8 47, label %L363 i8 98, label %L364 i8 102, label %L365 i8 110, label %L366 i8 114, label %L367 i8 116, label %L368 i8 117, label %L369 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L363)
L363:
  ; [sparrow-json.adb:235:49]
  ; CALL Put
  ; apply Put (procedure)
  %t113 = load i8, ptr %escaped_s11979
  %t116 = zext i8 %t113 to i32
  %t117 = icmp sge i32 %t116, 0
  %t118 = icmp sle i32 %t116, 255
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L372, label %L371, !prof !1
L371:
  br label %L329  ; bound check
L372:
  call void @put_s11962(ptr %__parent_frame, i8 %t113)
  br label %L362
  ; -- alternative #2 body (L364)
L364:
  ; [sparrow-json.adb:236:37]
  ; CALL Put
  ; apply Put (procedure)
  %t123 = zext i8 8 to i32
  %t124 = icmp sge i32 %t123, 0
  %t125 = icmp sle i32 %t123, 255
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L374, label %L373, !prof !1
L373:
  br label %L329  ; bound check
L374:
  call void @put_s11962(ptr %__parent_frame, i8 8)
  br label %L362
  ; -- alternative #3 body (L365)
L365:
  ; [sparrow-json.adb:237:37]
  ; CALL Put
  ; apply Put (procedure)
  %t130 = zext i8 12 to i32
  %t131 = icmp sge i32 %t130, 0
  %t132 = icmp sle i32 %t130, 255
  %t133 = and i1 %t131, %t132
  br i1 %t133, label %L376, label %L375, !prof !1
L375:
  br label %L329  ; bound check
L376:
  call void @put_s11962(ptr %__parent_frame, i8 12)
  br label %L362
  ; -- alternative #4 body (L366)
L366:
  ; [sparrow-json.adb:238:37]
  ; CALL Put
  ; apply Put (procedure)
  %t137 = zext i8 10 to i32
  %t138 = icmp sge i32 %t137, 0
  %t139 = icmp sle i32 %t137, 255
  %t140 = and i1 %t138, %t139
  br i1 %t140, label %L378, label %L377, !prof !1
L377:
  br label %L329  ; bound check
L378:
  call void @put_s11962(ptr %__parent_frame, i8 10)
  br label %L362
  ; -- alternative #5 body (L367)
L367:
  ; [sparrow-json.adb:239:37]
  ; CALL Put
  ; apply Put (procedure)
  %t144 = zext i8 13 to i32
  %t145 = icmp sge i32 %t144, 0
  %t146 = icmp sle i32 %t144, 255
  %t147 = and i1 %t145, %t146
  br i1 %t147, label %L380, label %L379, !prof !1
L379:
  br label %L329  ; bound check
L380:
  call void @put_s11962(ptr %__parent_frame, i8 13)
  br label %L362
  ; -- alternative #6 body (L368)
L368:
  ; [sparrow-json.adb:240:37]
  ; CALL Put
  ; apply Put (procedure)
  %t151 = zext i8 9 to i32
  %t152 = icmp sge i32 %t151, 0
  %t153 = icmp sle i32 %t151, 255
  %t154 = and i1 %t152, %t153
  br i1 %t154, label %L382, label %L381, !prof !1
L381:
  br label %L329  ; bound check
L382:
  call void @put_s11962(ptr %__parent_frame, i8 9)
  br label %L362
  ; -- alternative #7 body (L369)
L369:
  ; [sparrow-json.adb:241:37]
  ; CALL Unicode_Escape
  ; apply Unicode_Escape (procedure)
  call void @unicode_escape_s11973(ptr %__parent_frame)
  br label %L362
  ; -- alternative #8 body (L370)
L370:
  ; [sparrow-json.adb:242:40]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L362
  ; -- END CASE (L362)
L362:
  br label %L342
  ; -- alternative #3 body (L345)
L345:
  ; [sparrow-json.adb:246:19]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:247:19]
  ; RETURN from Parse_String
  ret void
  ; -- alternative #4 body (L346)
L346:
  ; [sparrow-json.adb:249:19]
  ; CALL Put
  ; apply Put (procedure)
  %t159 = call i8 @current_s11957(ptr %__parent_frame)
  %t162 = zext i8 %t159 to i32
  %t163 = icmp sge i32 %t162, 0
  %t164 = icmp sle i32 %t162, 255
  %t165 = and i1 %t163, %t164
  br i1 %t165, label %L384, label %L383, !prof !1
L383:
  br label %L329  ; bound check
L384:
  call void @put_s11962(ptr %__parent_frame, i8 %t159)
  ; [sparrow-json.adb:250:19]
  ; ASSIGN Next :=
  %t166 = load i32, ptr %__frame.next_s11954
  %t167 = add i32 0, 1
  %t169 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t166, i32 %t167)
  %t170 = extractvalue {i32, i1} %t169, 0
  %t171 = extractvalue {i32, i1} %t169, 1
  br i1 %t171, label %L385, label %L386, !prof !0
L385:
  br label %L329  ; arithmetic overflow
L386:
  %t175 = icmp sge i32 %t170, 1
  %t176 = icmp sle i32 %t170, 2147483647
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L388, label %L387, !prof !1
L387:
  br label %L329  ; bound check
L388:
  store i32 %t170, ptr %__frame.next_s11954  ; assignment
  br label %L342
  ; -- END CASE (L342)
L342:
  ; -- back to loop header
  br label %L334
  ; -- END LOOP (L336)
L336:
  ; [sparrow-json.adb:254:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Valid_Utf8 (function)
  %t179 = getelementptr i8, ptr %__frame.this_s11950, i64 32  ; field
  %t182 = getelementptr i8, ptr %__frame.this_s11950, i64 4  ; field
  %t183 = load i32, ptr %t182  ; .Text_Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t183, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t179, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.190 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.190
  %a1.last.addr.192 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.192
  %t194 = load i32, ptr %first_s11978, !range !10
  %t196 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t197 = load i32, ptr %t196  ; instance discriminant
  %t198 = sext i32 %t197 to i64
  %t199 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t200 = load i32, ptr %t199  ; instance discriminant
  %t201 = sext i32 %t200 to i64
  %t204 = add i64 0, 4
  %t206 = add i64 %t204, 4
  %t208 = add i64 %t206, 16
  %t210 = add i64 %t208, 4
  %t213 = sext i64 1 to i128
  %t214 = sext i64 %t201 to i128
  %t215 = sub i128 %t214, %t213
  %t216 = add i128 %t215, 1
  %t217 = icmp sgt i128 %t213, %t214
  %t218 = select i1 %t217, i128 0, i128 %t216
  %t219 = trunc i128 %t218 to i64
  %t220 = mul i64 1, %t219
  %t221 = add i64 %t210, %t220
  %t222 = getelementptr i8, ptr %__frame.this_s11950, i64 %t221  ; placed field
  %t223 = load i32, ptr %t222  ; .Text_Length
  %t224 = icmp slt i32 %t194, %a1.first
  %t225 = icmp sgt i32 %t194, %a1.last
  %t226 = or i1 %t224, %t225
  %t227 = icmp slt i32 %t223, %a1.first
  %t228 = or i1 %t226, %t227
  %t229 = icmp sgt i32 %t223, %a1.last
  %t230 = or i1 %t228, %t229
  %t231 = icmp sle i32 %t194, %t223
  %t232 = and i1 %t230, %t231
  br i1 %t232, label %L390, label %L391, !prof !0
L390:
  br label %L329  ; slice bound outside array
L391:
  %t233 = sub i32 %t194, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t233  ; &A (slice'FIRST)
  %a1.first.addr.236 = getelementptr inbounds i32, ptr %a.bounds.slot.235, i32 0
  store i32 %t194, ptr %a1.first.addr.236
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.slot.235, i32 1
  store i32 %t223, ptr %a1.last.addr.237
  %fat.data.238 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.239 = insertvalue {ptr, ptr} %fat.data.238, ptr %a.bounds.slot.235, 1
  %t240 = call i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr} %fat.239)
  %t242 = icmp ne i8 %t240, 0
  %t243 = xor i1 %t242, 1
  %t241 = zext i1 %t243 to i8
  %t244 = icmp ne i8 %t241, 0
  br i1 %t244, label %L392, label %L393  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L392:
  ; [sparrow-json.adb:255:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:256:13]
  ; RETURN from Parse_String
  ret void
L393:
  br label %L389
  ; -- END IF
L389:
  ; [sparrow-json.adb:259:10]
  ; ASSIGN Result :=
  %t249 = getelementptr i8, ptr %t248, i64 0  ; field
  %t250 = load i32, ptr %first_s11978, !range !10
  store i32 %t250, ptr %t249
  %t251 = getelementptr i8, ptr %t248, i64 4  ; field
  %t253 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t254 = load i32, ptr %t253  ; instance discriminant
  %t255 = sext i32 %t254 to i64
  %t256 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t257 = load i32, ptr %t256  ; instance discriminant
  %t258 = sext i32 %t257 to i64
  %t261 = add i64 0, 4
  %t263 = add i64 %t261, 4
  %t265 = add i64 %t263, 16
  %t267 = add i64 %t265, 4
  %t270 = sext i64 1 to i128
  %t271 = sext i64 %t258 to i128
  %t272 = sub i128 %t271, %t270
  %t273 = add i128 %t272, 1
  %t274 = icmp sgt i128 %t270, %t271
  %t275 = select i1 %t274, i128 0, i128 %t273
  %t276 = trunc i128 %t275 to i64
  %t277 = mul i64 1, %t276
  %t278 = add i64 %t267, %t277
  %t279 = getelementptr i8, ptr %__frame.this_s11950, i64 %t278  ; placed field
  %t280 = load i32, ptr %t279  ; .Text_Length
  store i32 %t280, ptr %t251
  call void @llvm.memmove.p0.p0.i64(ptr %result_s11977, ptr %t248, i64 8, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Unicode_Escape (nested)
  ; [sparrow-json.adb:160:7]
; ============================================================
define internal void @unicode_escape_s11973(ptr %__parent_frame) {
entry:
  %high_s11974 = alloca i32
  %low_s11975 = alloca i32
  %t7 = alloca i32  ; copy-in/copy-out temp
  %t46 = alloca i32  ; copy-in/copy-out temp
  %t5 = getelementptr i8, ptr %__parent_frame, i64 32
  %__frame.options_s11953 = load ptr, ptr %t5
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  ; [sparrow-json.adb:162:10]
  ; VAR High : i32
  ; VAR Low : i32
  ; [sparrow-json.adb:165:10]
  ; CALL Hex_Quad
  ; apply Hex_Quad (procedure)
  %t8 = load i32, ptr %high_s11974
  store i32 %t8, ptr %t7  ; copy-in
  call void @hex_quad_s11969(ptr %__parent_frame, ptr %t7)
  %t9 = load i32, ptr %t7  ; copy-out
  %t12 = icmp sge i32 %t9, 0
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L397, label %L396, !prof !1
L396:
  br label %L398
L398:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L397:
  store i32 %t9, ptr %high_s11974  ; OUT param copy-back
  ; [sparrow-json.adb:166:10]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i8, ptr %__frame.failed_s11955
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L400, label %L401  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L400:
  ; [sparrow-json.adb:167:13]
  ; RETURN from Unicode_Escape
  ret void
L401:
  br label %L399
  ; -- END IF
L399:
  ; [sparrow-json.adb:170:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t18 = load i32, ptr %high_s11974
  ; -- dispatch 4 alternative(s): 1 switch entry(s), 2 range compare(s)
  %t21 = icmp sge i32 %t18, 55296
  %t22 = icmp sle i32 %t18, 56319
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L403, label %L407
L407:
  %t26 = icmp sge i32 %t18, 56320
  %t27 = icmp sle i32 %t18, 57343
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L404, label %L408
L408:
  switch i32 %t18, label %L406 [ i32 0, label %L405 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L403)
L403:
  ; [sparrow-json.adb:172:16]
  ; CALL Expect
  ; apply Expect (procedure)
  %t29 = add i8 0, 92
  %t32 = zext i8 %t29 to i32
  %t33 = icmp sge i32 %t32, 0
  %t34 = icmp sle i32 %t32, 255
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L410, label %L409, !prof !1
L409:
  br label %L398  ; bound check
L410:
  call void @expect_s11959(ptr %__parent_frame, i8 %t29)
  ; [sparrow-json.adb:173:16]
  ; CALL Expect
  ; apply Expect (procedure)
  %t36 = add i8 0, 117
  %t39 = zext i8 %t36 to i32
  %t40 = icmp sge i32 %t39, 0
  %t41 = icmp sle i32 %t39, 255
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L412, label %L411, !prof !1
L411:
  br label %L398  ; bound check
L412:
  call void @expect_s11959(ptr %__parent_frame, i8 %t36)
  ; [sparrow-json.adb:174:16]
  ; IF statement
  ; -- evaluate condition
  %t43 = load i8, ptr %__frame.failed_s11955
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L414, label %L415  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L414:
  ; [sparrow-json.adb:175:19]
  ; RETURN from Unicode_Escape
  ret void
L415:
  br label %L413
  ; -- END IF
L413:
  ; [sparrow-json.adb:178:16]
  ; CALL Hex_Quad
  ; apply Hex_Quad (procedure)
  %t47 = load i32, ptr %low_s11975
  store i32 %t47, ptr %t46  ; copy-in
  call void @hex_quad_s11969(ptr %__parent_frame, ptr %t46)
  %t48 = load i32, ptr %t46  ; copy-out
  %t51 = icmp sge i32 %t48, 0
  %t52 = icmp sle i32 %t48, 2147483647
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L417, label %L416, !prof !1
L416:
  br label %L398  ; bound check
L417:
  store i32 %t48, ptr %low_s11975  ; OUT param copy-back
  ; [sparrow-json.adb:179:16]
  ; IF statement
  ; -- evaluate condition
  %t54 = load i8, ptr %__frame.failed_s11955
  %t55 = icmp ne i8 %t54, 0
  br label %Lorelse_check421
Lorelse_check421:
  br i1 %t55, label %Lorelse_done420, label %Lorelse_right419
Lorelse_right419:
  %t56 = load i32, ptr %low_s11975
  %t57 = add i32 0, 56320
  %t58 = add i32 0, 57343
  %t59 = icmp sge i32 %t56, %t57
  %t60 = icmp sle i32 %t56, %t58
  %t61 = and i1 %t59, %t60
  %t62 = xor i1 %t61, 1
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br label %Lorelse_merge422
Lorelse_merge422:
  br label %Lorelse_done420
Lorelse_done420:
  %t65 = phi i1 [ true, %Lorelse_check421 ], [ %t64, %Lorelse_merge422 ]
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L423, label %L424  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L423:
  ; [sparrow-json.adb:180:19]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:181:19]
  ; RETURN from Unicode_Escape
  ret void
L424:
  br label %L418
  ; -- END IF
L418:
  ; [sparrow-json.adb:184:16]
  ; CALL Put_Utf8
  ; apply Put_Utf8 (procedure)
  %t70 = add i32 0, 65536
  %t71 = load i32, ptr %high_s11974
  %t72 = add i32 0, 55296
  %t74 = sub nsw i32 %t71, %t72  ; wrapping here is erroneous or impossible
  %t75 = add i32 0, 1024
  %t77 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t74, i32 %t75)
  %t78 = extractvalue {i32, i1} %t77, 0
  %t79 = extractvalue {i32, i1} %t77, 1
  br i1 %t79, label %L425, label %L426, !prof !0
L425:
  br label %L398  ; arithmetic overflow
L426:
  %t81 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t78)
  %t82 = extractvalue {i32, i1} %t81, 0
  %t83 = extractvalue {i32, i1} %t81, 1
  br i1 %t83, label %L427, label %L428, !prof !0
L427:
  br label %L398  ; arithmetic overflow
L428:
  %t84 = load i32, ptr %low_s11975
  %t85 = add i32 0, 56320
  %t87 = sub nsw i32 %t84, %t85  ; wrapping here is erroneous or impossible
  %t89 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t82, i32 %t87)
  %t90 = extractvalue {i32, i1} %t89, 0
  %t91 = extractvalue {i32, i1} %t89, 1
  br i1 %t91, label %L429, label %L430, !prof !0
L429:
  br label %L398  ; arithmetic overflow
L430:
  %t94 = icmp sge i32 %t90, 0
  %t95 = icmp sle i32 %t90, 1114111
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L432, label %L431, !prof !1
L431:
  br label %L398  ; bound check
L432:
  call void @put_utf8_s11965(ptr %__parent_frame, i32 %t90)
  br label %L402
  ; -- alternative #2 body (L404)
L404:
  ; [sparrow-json.adb:186:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L402
  ; -- alternative #3 body (L405)
L405:
  ; [sparrow-json.adb:188:16]
  ; IF statement
  ; -- evaluate condition
  %t100 = getelementptr i8, ptr %__frame.options_s11953, i64 0  ; field
  %t101 = load i8, ptr %t100  ; .Allow_Nul
  %t102 = icmp ne i8 %t101, 0
  br i1 %t102, label %L434, label %L435  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L434:
  ; [sparrow-json.adb:189:19]
  ; CALL Put
  ; apply Put (procedure)
  %t106 = zext i8 0 to i32
  %t107 = icmp sge i32 %t106, 0
  %t108 = icmp sle i32 %t106, 255
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L437, label %L436, !prof !1
L436:
  br label %L398  ; bound check
L437:
  call void @put_s11962(ptr %__parent_frame, i8 0)
  br label %L433
L435:
  ; -- ELSE branch
  ; [sparrow-json.adb:191:19]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L433
  ; -- END IF
L433:
  br label %L402
  ; -- alternative #4 body (L406)
L406:
  ; [sparrow-json.adb:194:16]
  ; CALL Put_Utf8
  ; apply Put_Utf8 (procedure)
  %t112 = load i32, ptr %high_s11974
  %t115 = icmp sge i32 %t112, 0
  %t116 = icmp sle i32 %t112, 1114111
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L439, label %L438, !prof !1
L438:
  br label %L398  ; bound check
L439:
  call void @put_utf8_s11965(ptr %__parent_frame, i32 %t112)
  br label %L402
  ; -- END CASE (L402)
L402:
  ret void
}


; ============================================================
; PROCEDURE Hex_Quad (nested)
  ; [sparrow-json.adb:130:7]
; ============================================================
define internal void @hex_quad_s11969(ptr %__parent_frame, ptr nonnull noalias nocapture dereferenceable(4) %p0) {
entry:
  %digit_s11971 = alloca i32
  %count_s11972 = alloca i32  ; loop parameter
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  %result_s11970 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.adb:132:10]
  ; VAR Digit : i32
  ; [sparrow-json.adb:134:10]
  ; ASSIGN Result :=
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %result_s11970  ; assignment
  ; [sparrow-json.adb:135:10]
  ; FOR Count IN  ... LOOP
  ; -- storage for loop parameter Count
  ; -- compute range bounds
  %t7 = add i32 0, 1
  %t8 = add i32 0, 4
  ; -- loop.entry: no iteration at all if the range is null
  %Count.range.null = icmp sgt i32 %t7, %t8
  br i1 %Count.range.null, label %L445, label %L442, !prof !5  ; -> loop.exit / loop.init
L442:
  store i32 %t7, ptr %count_s11972
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L443
L443:
  %t11 = load i32, ptr %count_s11972
  ; [sparrow-json.adb:136:13]
  ; IF statement
  ; -- evaluate condition
  %t12 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L447, label %L448  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L447:
  ; [sparrow-json.adb:137:16]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:138:16]
  ; RETURN from Hex_Quad
  ret void
L448:
  br label %L446
  ; -- END IF
L446:
  ; [sparrow-json.adb:141:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t16 = call i8 @current_s11957(ptr %__parent_frame)
  ; -- dispatch 4 alternative(s): 22 switch entry(s), 0 range compare(s)
  switch i8 %t16, label %L453 [ i8 48, label %L450 i8 49, label %L450 i8 50, label %L450 i8 51, label %L450 i8 52, label %L450 i8 53, label %L450 i8 54, label %L450 i8 55, label %L450 i8 56, label %L450 i8 57, label %L450 i8 97, label %L451 i8 98, label %L451 i8 99, label %L451 i8 100, label %L451 i8 101, label %L451 i8 102, label %L451 i8 65, label %L452 i8 66, label %L452 i8 67, label %L452 i8 68, label %L452 i8 69, label %L452 i8 70, label %L452 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L450)
L450:
  ; [sparrow-json.adb:142:35]
  ; ASSIGN Digit :=
  %t18 = call i8 @current_s11957(ptr %__parent_frame)
  %t19 = zext i8 %t18 to i32
  %t21 = add i8 0, 48
  %t22 = zext i8 %t21 to i32
  %t24 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t19, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L454, label %L455, !prof !0
L454:
  br label %L456
L456:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L455:
  %t31 = icmp sge i32 %t25, 0
  %t32 = icmp sle i32 %t25, 2147483647
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L458, label %L457, !prof !1
L457:
  br label %L456  ; bound check
L458:
  store i32 %t25, ptr %digit_s11971  ; assignment
  br label %L449
  ; -- alternative #2 body (L451)
L451:
  ; [sparrow-json.adb:143:35]
  ; ASSIGN Digit :=
  %t35 = call i8 @current_s11957(ptr %__parent_frame)
  %t36 = zext i8 %t35 to i32
  %t38 = add i8 0, 97
  %t39 = zext i8 %t38 to i32
  %t41 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t36, i32 %t39)
  %t42 = extractvalue {i32, i1} %t41, 0
  %t43 = extractvalue {i32, i1} %t41, 1
  br i1 %t43, label %L459, label %L460, !prof !0
L459:
  br label %L456  ; arithmetic overflow
L460:
  %t44 = add i32 0, 10
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t42, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L461, label %L462, !prof !0
L461:
  br label %L456  ; arithmetic overflow
L462:
  %t52 = icmp sge i32 %t47, 0
  %t53 = icmp sle i32 %t47, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L464, label %L463, !prof !1
L463:
  br label %L456  ; bound check
L464:
  store i32 %t47, ptr %digit_s11971  ; assignment
  br label %L449
  ; -- alternative #3 body (L452)
L452:
  ; [sparrow-json.adb:144:35]
  ; ASSIGN Digit :=
  %t56 = call i8 @current_s11957(ptr %__parent_frame)
  %t57 = zext i8 %t56 to i32
  %t59 = add i8 0, 65
  %t60 = zext i8 %t59 to i32
  %t62 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t57, i32 %t60)
  %t63 = extractvalue {i32, i1} %t62, 0
  %t64 = extractvalue {i32, i1} %t62, 1
  br i1 %t64, label %L465, label %L466, !prof !0
L465:
  br label %L456  ; arithmetic overflow
L466:
  %t65 = add i32 0, 10
  %t67 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t63, i32 %t65)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L467, label %L468, !prof !0
L467:
  br label %L456  ; arithmetic overflow
L468:
  %t73 = icmp sge i32 %t68, 0
  %t74 = icmp sle i32 %t68, 2147483647
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L470, label %L469, !prof !1
L469:
  br label %L456  ; bound check
L470:
  store i32 %t68, ptr %digit_s11971  ; assignment
  br label %L449
  ; -- alternative #4 body (L453)
L453:
  ; [sparrow-json.adb:146:19]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  ; [sparrow-json.adb:147:19]
  ; RETURN from Hex_Quad
  ret void
  ; -- END CASE (L449)
L449:
  ; [sparrow-json.adb:150:13]
  ; ASSIGN Result :=
  %t78 = load i32, ptr %result_s11970, !range !9
  %t79 = add i32 0, 16
  %t81 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t78, i32 %t79)
  %t82 = extractvalue {i32, i1} %t81, 0
  %t83 = extractvalue {i32, i1} %t81, 1
  br i1 %t83, label %L471, label %L472, !prof !0
L471:
  br label %L456  ; arithmetic overflow
L472:
  %t84 = load i32, ptr %digit_s11971
  %t86 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t82, i32 %t84)
  %t87 = extractvalue {i32, i1} %t86, 0
  %t88 = extractvalue {i32, i1} %t86, 1
  br i1 %t88, label %L473, label %L474, !prof !0
L473:
  br label %L456  ; arithmetic overflow
L474:
  %t92 = icmp sge i32 %t87, 0
  %t93 = icmp sle i32 %t87, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L476, label %L475, !prof !1
L475:
  br label %L456  ; bound check
L476:
  store i32 %t87, ptr %result_s11970  ; assignment
  ; [sparrow-json.adb:151:13]
  ; ASSIGN Next :=
  %t95 = load i32, ptr %__frame.next_s11954
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L477, label %L478, !prof !0
L477:
  br label %L456  ; arithmetic overflow
L478:
  %t104 = icmp sge i32 %t99, 1
  %t105 = icmp sle i32 %t99, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L480, label %L479, !prof !1
L479:
  br label %L456  ; bound check
L480:
  store i32 %t99, ptr %__frame.next_s11954  ; assignment
  br label %L444
L444:
  %Count.at.last = icmp eq i32 %t11, %t8
  br i1 %Count.at.last, label %L445, label %L481  ; -> loop.exit / loop.inc
L481:
  %t108 = add nsw i32 %t11, 1
  store i32 %t108, ptr %count_s11972
  br label %L443
L445:
  ret void
}


; ============================================================
; PROCEDURE Put_Utf8 (nested)
  ; [sparrow-json.adb:98:7]
; ============================================================
define internal void @put_utf8_s11965(ptr %__parent_frame, i32 %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %point_s11966 = alloca i32
  ; Frame for nested function access
  %t5 = getelementptr i8, ptr %__frame_base, i64 8
  store ptr %__parent_frame, ptr %t5
  store i32 %p0, ptr %point_s11966
  store i1 true, ptr @continuation_s11967.elab  ; Continuation body elaborated
  ; [sparrow-json.adb:107:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t6 = load i32, ptr %point_s11966, !range !12
  ; -- dispatch 4 alternative(s): 128 switch entry(s), 2 range compare(s)
  %t9 = icmp sge i32 %t6, 128
  %t10 = icmp sle i32 %t6, 2047
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L486, label %L489
L489:
  %t14 = icmp sge i32 %t6, 2048
  %t15 = icmp sle i32 %t6, 65535
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L487, label %L490
L490:
  switch i32 %t6, label %L488 [ i32 0, label %L485 i32 1, label %L485 i32 2, label %L485 i32 3, label %L485 i32 4, label %L485 i32 5, label %L485 i32 6, label %L485 i32 7, label %L485 i32 8, label %L485 i32 9, label %L485 i32 10, label %L485 i32 11, label %L485 i32 12, label %L485 i32 13, label %L485 i32 14, label %L485 i32 15, label %L485 i32 16, label %L485 i32 17, label %L485 i32 18, label %L485 i32 19, label %L485 i32 20, label %L485 i32 21, label %L485 i32 22, label %L485 i32 23, label %L485 i32 24, label %L485 i32 25, label %L485 i32 26, label %L485 i32 27, label %L485 i32 28, label %L485 i32 29, label %L485 i32 30, label %L485 i32 31, label %L485 i32 32, label %L485 i32 33, label %L485 i32 34, label %L485 i32 35, label %L485 i32 36, label %L485 i32 37, label %L485 i32 38, label %L485 i32 39, label %L485 i32 40, label %L485 i32 41, label %L485 i32 42, label %L485 i32 43, label %L485 i32 44, label %L485 i32 45, label %L485 i32 46, label %L485 i32 47, label %L485 i32 48, label %L485 i32 49, label %L485 i32 50, label %L485 i32 51, label %L485 i32 52, label %L485 i32 53, label %L485 i32 54, label %L485 i32 55, label %L485 i32 56, label %L485 i32 57, label %L485 i32 58, label %L485 i32 59, label %L485 i32 60, label %L485 i32 61, label %L485 i32 62, label %L485 i32 63, label %L485 i32 64, label %L485 i32 65, label %L485 i32 66, label %L485 i32 67, label %L485 i32 68, label %L485 i32 69, label %L485 i32 70, label %L485 i32 71, label %L485 i32 72, label %L485 i32 73, label %L485 i32 74, label %L485 i32 75, label %L485 i32 76, label %L485 i32 77, label %L485 i32 78, label %L485 i32 79, label %L485 i32 80, label %L485 i32 81, label %L485 i32 82, label %L485 i32 83, label %L485 i32 84, label %L485 i32 85, label %L485 i32 86, label %L485 i32 87, label %L485 i32 88, label %L485 i32 89, label %L485 i32 90, label %L485 i32 91, label %L485 i32 92, label %L485 i32 93, label %L485 i32 94, label %L485 i32 95, label %L485 i32 96, label %L485 i32 97, label %L485 i32 98, label %L485 i32 99, label %L485 i32 100, label %L485 i32 101, label %L485 i32 102, label %L485 i32 103, label %L485 i32 104, label %L485 i32 105, label %L485 i32 106, label %L485 i32 107, label %L485 i32 108, label %L485 i32 109, label %L485 i32 110, label %L485 i32 111, label %L485 i32 112, label %L485 i32 113, label %L485 i32 114, label %L485 i32 115, label %L485 i32 116, label %L485 i32 117, label %L485 i32 118, label %L485 i32 119, label %L485 i32 120, label %L485 i32 121, label %L485 i32 122, label %L485 i32 123, label %L485 i32 124, label %L485 i32 125, label %L485 i32 126, label %L485 i32 127, label %L485 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L485)
L485:
  ; [sparrow-json.adb:109:16]
  ; CALL Put
  ; apply Put (procedure)
  %t18 = load i32, ptr %point_s11966, !range !12
  %t19 = icmp slt i32 %t18, 0
  br i1 %t19, label %L493, label %L491, !prof !0
L491:
  %t20 = icmp sgt i32 %t18, 255
  br i1 %t20, label %L493, label %L492, !prof !0
L493:
  br label %L494
L494:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; 'VAL
  unreachable
L492:
  %t22 = trunc i32 %t18 to i8
  %t25 = zext i8 %t22 to i32
  %t26 = icmp sge i32 %t25, 0
  %t27 = icmp sle i32 %t25, 255
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L496, label %L495, !prof !1
L495:
  br label %L494  ; bound check
L496:
  call void @put_s11962(ptr %__parent_frame, i8 %t22)
  br label %L484
  ; -- alternative #2 body (L486)
L486:
  ; [sparrow-json.adb:111:16]
  ; CALL Put
  ; apply Put (procedure)
  %t30 = add i32 0, 192
  %t31 = load i32, ptr %point_s11966, !range !12
  %t32 = add i32 0, 64
  %t33 = udiv i32 %t31, %t32
  %t35 = add nsw i32 %t30, %t33  ; wrapping here is erroneous or impossible
  %t36 = icmp slt i32 %t35, 0
  br i1 %t36, label %L499, label %L497, !prof !0
L497:
  %t37 = icmp sgt i32 %t35, 255
  br i1 %t37, label %L499, label %L498, !prof !0
L499:
  br label %L494  ; 'VAL
L498:
  %t38 = trunc i32 %t35 to i8
  %t41 = zext i8 %t38 to i32
  %t42 = icmp sge i32 %t41, 0
  %t43 = icmp sle i32 %t41, 255
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L501, label %L500, !prof !1
L500:
  br label %L494  ; bound check
L501:
  call void @put_s11962(ptr %__parent_frame, i8 %t38)
  ; [sparrow-json.adb:112:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Continuation (function)
  %t45 = load i32, ptr %point_s11966, !range !12
  %t46 = call i8 @continuation_s11967(ptr %__frame_base, i32 %t45)
  %t49 = zext i8 %t46 to i32
  %t50 = icmp sge i32 %t49, 0
  %t51 = icmp sle i32 %t49, 255
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L503, label %L502, !prof !1
L502:
  br label %L494  ; bound check
L503:
  call void @put_s11962(ptr %__parent_frame, i8 %t46)
  br label %L484
  ; -- alternative #3 body (L487)
L487:
  ; [sparrow-json.adb:114:16]
  ; CALL Put
  ; apply Put (procedure)
  %t54 = add i32 0, 224
  %t55 = load i32, ptr %point_s11966, !range !12
  %t56 = add i32 0, 4096
  %t57 = udiv i32 %t55, %t56
  %t59 = add nsw i32 %t54, %t57  ; wrapping here is erroneous or impossible
  %t60 = icmp slt i32 %t59, 0
  br i1 %t60, label %L506, label %L504, !prof !0
L504:
  %t61 = icmp sgt i32 %t59, 255
  br i1 %t61, label %L506, label %L505, !prof !0
L506:
  br label %L494  ; 'VAL
L505:
  %t62 = trunc i32 %t59 to i8
  %t65 = zext i8 %t62 to i32
  %t66 = icmp sge i32 %t65, 0
  %t67 = icmp sle i32 %t65, 255
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L508, label %L507, !prof !1
L507:
  br label %L494  ; bound check
L508:
  call void @put_s11962(ptr %__parent_frame, i8 %t62)
  ; [sparrow-json.adb:115:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Continuation (function)
  %t69 = load i32, ptr %point_s11966, !range !12
  %t70 = add i32 0, 64
  %t71 = udiv i32 %t69, %t70
  %t72 = call i8 @continuation_s11967(ptr %__frame_base, i32 %t71)
  %t75 = zext i8 %t72 to i32
  %t76 = icmp sge i32 %t75, 0
  %t77 = icmp sle i32 %t75, 255
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L510, label %L509, !prof !1
L509:
  br label %L494  ; bound check
L510:
  call void @put_s11962(ptr %__parent_frame, i8 %t72)
  ; [sparrow-json.adb:116:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Continuation (function)
  %t79 = load i32, ptr %point_s11966, !range !12
  %t80 = call i8 @continuation_s11967(ptr %__frame_base, i32 %t79)
  %t83 = zext i8 %t80 to i32
  %t84 = icmp sge i32 %t83, 0
  %t85 = icmp sle i32 %t83, 255
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L512, label %L511, !prof !1
L511:
  br label %L494  ; bound check
L512:
  call void @put_s11962(ptr %__parent_frame, i8 %t80)
  br label %L484
  ; -- alternative #4 body (L488)
L488:
  ; [sparrow-json.adb:118:16]
  ; CALL Put
  ; apply Put (procedure)
  %t88 = add i32 0, 240
  %t89 = load i32, ptr %point_s11966, !range !12
  %t90 = add i32 0, 262144
  %t91 = udiv i32 %t89, %t90
  %t93 = add nsw i32 %t88, %t91  ; wrapping here is erroneous or impossible
  %t94 = icmp slt i32 %t93, 0
  br i1 %t94, label %L515, label %L513, !prof !0
L513:
  %t95 = icmp sgt i32 %t93, 255
  br i1 %t95, label %L515, label %L514, !prof !0
L515:
  br label %L494  ; 'VAL
L514:
  %t96 = trunc i32 %t93 to i8
  %t99 = zext i8 %t96 to i32
  %t100 = icmp sge i32 %t99, 0
  %t101 = icmp sle i32 %t99, 255
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L517, label %L516, !prof !1
L516:
  br label %L494  ; bound check
L517:
  call void @put_s11962(ptr %__parent_frame, i8 %t96)
  ; [sparrow-json.adb:119:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Continuation (function)
  %t103 = load i32, ptr %point_s11966, !range !12
  %t104 = add i32 0, 4096
  %t105 = udiv i32 %t103, %t104
  %t106 = call i8 @continuation_s11967(ptr %__frame_base, i32 %t105)
  %t109 = zext i8 %t106 to i32
  %t110 = icmp sge i32 %t109, 0
  %t111 = icmp sle i32 %t109, 255
  %t112 = and i1 %t110, %t111
  br i1 %t112, label %L519, label %L518, !prof !1
L518:
  br label %L494  ; bound check
L519:
  call void @put_s11962(ptr %__parent_frame, i8 %t106)
  ; [sparrow-json.adb:120:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Continuation (function)
  %t113 = load i32, ptr %point_s11966, !range !12
  %t114 = add i32 0, 64
  %t115 = udiv i32 %t113, %t114
  %t116 = call i8 @continuation_s11967(ptr %__frame_base, i32 %t115)
  %t119 = zext i8 %t116 to i32
  %t120 = icmp sge i32 %t119, 0
  %t121 = icmp sle i32 %t119, 255
  %t122 = and i1 %t120, %t121
  br i1 %t122, label %L521, label %L520, !prof !1
L520:
  br label %L494  ; bound check
L521:
  call void @put_s11962(ptr %__parent_frame, i8 %t116)
  ; [sparrow-json.adb:121:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Continuation (function)
  %t123 = load i32, ptr %point_s11966, !range !12
  %t124 = call i8 @continuation_s11967(ptr %__frame_base, i32 %t123)
  %t127 = zext i8 %t124 to i32
  %t128 = icmp sge i32 %t127, 0
  %t129 = icmp sle i32 %t127, 255
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L523, label %L522, !prof !1
L522:
  br label %L494  ; bound check
L523:
  call void @put_s11962(ptr %__parent_frame, i8 %t124)
  br label %L484
  ; -- END CASE (L484)
L484:
  ret void
}


; ============================================================
; FUNCTION Continuation (nested)
  ; [sparrow-json.adb:105:10]
; ============================================================
define internal i8 @continuation_s11967(ptr %__parent_frame, i32 %p0) inlinehint {
entry:
  %bits_s11968 = alloca i32
  store i32 %p0, ptr %bits_s11968
  ; [sparrow-json.adb:105:69]
  ; RETURN from Continuation
  %t6 = add i32 0, 128
  %t7 = load i32, ptr %bits_s11968, !range !9
  %t8 = add i32 0, 64
  %t9 = and i32 %t7, 63  ; mod a power of two
  %t11 = add nsw i32 %t6, %t9  ; wrapping here is erroneous or impossible
  %t12 = icmp slt i32 %t11, 0
  br i1 %t12, label %L528, label %L526, !prof !0
L526:
  %t13 = icmp sgt i32 %t11, 255
  br i1 %t13, label %L528, label %L527, !prof !0
L528:
  br label %L529
L529:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; 'VAL
  unreachable
L527:
  %t15 = trunc i32 %t11 to i8
  %t18 = zext i8 %t15 to i32
  %t19 = icmp sge i32 %t18, 0
  %t20 = icmp sle i32 %t18, 255
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L531, label %L530, !prof !1
L530:
  br label %L529  ; bound check
L531:
  ret i8 %t15
}


; ============================================================
; PROCEDURE Put (nested)
  ; [sparrow-json.adb:82:7]
; ============================================================
define internal void @put_s11962(ptr %__parent_frame, i8 %p0) {
entry:
  %symbol_s11963 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i8 %p0, ptr %symbol_s11963
  ; [sparrow-json.adb:84:10]
  ; IF statement
  ; -- evaluate condition
  %t7 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t8 = load i32, ptr %t7  ; instance discriminant
  %t9 = sext i32 %t8 to i64
  %t10 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t11 = load i32, ptr %t10  ; instance discriminant
  %t12 = sext i32 %t11 to i64
  %t15 = add i64 0, 4
  %t17 = add i64 %t15, 4
  %t19 = add i64 %t17, 16
  %t21 = add i64 %t19, 4
  %t24 = sext i64 1 to i128
  %t25 = sext i64 %t12 to i128
  %t26 = sub i128 %t25, %t24
  %t27 = add i128 %t26, 1
  %t28 = icmp sgt i128 %t24, %t25
  %t29 = select i1 %t28, i128 0, i128 %t27
  %t30 = trunc i128 %t29 to i64
  %t31 = mul i64 1, %t30
  %t32 = add i64 %t21, %t31
  %t33 = getelementptr i8, ptr %__frame.this_s11950, i64 %t32  ; placed field
  %t34 = load i32, ptr %t33  ; .Text_Length
  %t36 = getelementptr i8, ptr %__frame.this_s11950, i64 4  ; field
  %t37 = load i32, ptr %t36  ; .Text_Capacity
  %t38 = icmp sge i32 %t34, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L535, label %L536  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L535:
  ; [sparrow-json.adb:85:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L534
L536:
  ; -- ELSE branch
  ; [sparrow-json.adb:87:13]
  ; ASSIGN .Text_Length :=
  %t44 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t45 = load i32, ptr %t44  ; instance discriminant
  %t46 = sext i32 %t45 to i64
  %t47 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t48 = load i32, ptr %t47  ; instance discriminant
  %t49 = sext i32 %t48 to i64
  %t52 = add i64 0, 4
  %t54 = add i64 %t52, 4
  %t56 = add i64 %t54, 16
  %t58 = add i64 %t56, 4
  %t61 = sext i64 1 to i128
  %t62 = sext i64 %t49 to i128
  %t63 = sub i128 %t62, %t61
  %t64 = add i128 %t63, 1
  %t65 = icmp sgt i128 %t61, %t62
  %t66 = select i1 %t65, i128 0, i128 %t64
  %t67 = trunc i128 %t66 to i64
  %t68 = mul i64 1, %t67
  %t69 = add i64 %t58, %t68
  %t70 = getelementptr i8, ptr %__frame.this_s11950, i64 %t69  ; placed field
  %t72 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t73 = load i32, ptr %t72  ; instance discriminant
  %t74 = sext i32 %t73 to i64
  %t75 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t76 = load i32, ptr %t75  ; instance discriminant
  %t77 = sext i32 %t76 to i64
  %t80 = add i64 0, 4
  %t82 = add i64 %t80, 4
  %t84 = add i64 %t82, 16
  %t86 = add i64 %t84, 4
  %t89 = sext i64 1 to i128
  %t90 = sext i64 %t77 to i128
  %t91 = sub i128 %t90, %t89
  %t92 = add i128 %t91, 1
  %t93 = icmp sgt i128 %t89, %t90
  %t94 = select i1 %t93, i128 0, i128 %t92
  %t95 = trunc i128 %t94 to i64
  %t96 = mul i64 1, %t95
  %t97 = add i64 %t86, %t96
  %t98 = getelementptr i8, ptr %__frame.this_s11950, i64 %t97  ; placed field
  %t99 = load i32, ptr %t98  ; .Text_Length
  %t100 = add i32 0, 1
  %t102 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t99, i32 %t100)
  %t103 = extractvalue {i32, i1} %t102, 0
  %t104 = extractvalue {i32, i1} %t102, 1
  br i1 %t104, label %L537, label %L538, !prof !0
L537:
  br label %L539
L539:
  %t105 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t105)  ; arithmetic overflow
  unreachable
L538:
  %t108 = icmp sge i32 %t103, 0
  %t109 = icmp sle i32 %t103, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L541, label %L540, !prof !1
L540:
  br label %L539  ; bound check
L541:
  store i32 %t103, ptr %t70  ; assignment
  ; [sparrow-json.adb:88:13]
  ; ASSIGN indexed/slice :=
  %t112 = getelementptr i8, ptr %__frame.this_s11950, i64 32  ; field
  %t115 = getelementptr i8, ptr %__frame.this_s11950, i64 4  ; field
  %t116 = load i32, ptr %t115  ; .Text_Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t116, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t112, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.125
  %t128 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t129 = load i32, ptr %t128  ; instance discriminant
  %t130 = sext i32 %t129 to i64
  %t131 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t132 = load i32, ptr %t131  ; instance discriminant
  %t133 = sext i32 %t132 to i64
  %t136 = add i64 0, 4
  %t138 = add i64 %t136, 4
  %t140 = add i64 %t138, 16
  %t142 = add i64 %t140, 4
  %t145 = sext i64 1 to i128
  %t146 = sext i64 %t133 to i128
  %t147 = sub i128 %t146, %t145
  %t148 = add i128 %t147, 1
  %t149 = icmp sgt i128 %t145, %t146
  %t150 = select i1 %t149, i128 0, i128 %t148
  %t151 = trunc i128 %t150 to i64
  %t152 = mul i64 1, %t151
  %t153 = add i64 %t142, %t152
  %t154 = getelementptr i8, ptr %__frame.this_s11950, i64 %t153  ; placed field
  %t155 = load i32, ptr %t154  ; .Text_Length
  %a.last = sext i32 %t155 to i64
  %t157 = sext i32 %a1.first to i64
  %t158 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t157  ; index - first
  %t160 = sub i64 %t158, %t157
  %t161 = add i64 %t160, 1
  %t162 = icmp slt i64 %t161, 1
  %index.room = select i1 %t162, i64 0, i64 %t161  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L542, label %L543, !prof !0
L542:
  br label %L539  ; index check failed
L543:
  %t165 = sext i32 %t155 to i64
  %t166 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t165, %t166  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t169 = load i8, ptr %symbol_s11963
  ; bound check omitted: the operands confine the value to Char
  store i8 %t169, ptr %a.elt.addr  ; assignment
  br label %L534
  ; -- END IF
L534:
  ret void
}


; ============================================================
; PROCEDURE Skip_Whitespace (nested)
  ; [sparrow-json.adb:71:7]
; ============================================================
define internal void @skip_whitespace_s11961(ptr %__parent_frame) {
entry:
  %t12 = alloca i1  ; membership choices
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  ; [sparrow-json.adb:73:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L546
  ; -- loop header (L546)
L546:
  ; -- WHILE condition
  %t6 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br label %Landthen_check551
Landthen_check551:
  br i1 %t10, label %Landthen_right549, label %Landthen_done550
Landthen_right549:
  %t11 = call i8 @current_s11957(ptr %__parent_frame)
  store i1 true, ptr %t12
  %t13 = add i8 0, 32
  %t14 = icmp eq i8 %t11, %t13
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t12
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t12
  %t18 = load i1, ptr %t12
  br i1 %t18, label %L553, label %L552  ; try the next choice while none has matched
L553:
  %t20 = icmp eq i8 %t11, 9
  %t21 = xor i1 %t20, 1
  %t22 = load i1, ptr %t12
  %t23 = and i1 %t22, %t21
  store i1 %t23, ptr %t12
  %t24 = load i1, ptr %t12
  br i1 %t24, label %L554, label %L552  ; try the next choice while none has matched
L554:
  %t26 = icmp eq i8 %t11, 10
  %t27 = xor i1 %t26, 1
  %t28 = load i1, ptr %t12
  %t29 = and i1 %t28, %t27
  store i1 %t29, ptr %t12
  %t30 = load i1, ptr %t12
  br i1 %t30, label %L555, label %L552  ; try the next choice while none has matched
L555:
  %t32 = icmp eq i8 %t11, 13
  %t33 = xor i1 %t32, 1
  %t34 = load i1, ptr %t12
  %t35 = and i1 %t34, %t33
  store i1 %t35, ptr %t12
  br label %L552
L552:
  %t36 = load i1, ptr %t12
  %t37 = xor i1 %t36, 1
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Landthen_merge556
Landthen_merge556:
  br label %Landthen_done550
Landthen_done550:
  %t40 = phi i1 [ false, %Landthen_check551 ], [ %t39, %Landthen_merge556 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L547, label %L548  ; WHILE cond -> body/exit
  ; -- loop body (L547)
L547:
  ; [sparrow-json.adb:74:13]
  ; ASSIGN Next :=
  %t43 = load i32, ptr %__frame.next_s11954
  %t44 = add i32 0, 1
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t43, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L557, label %L558, !prof !0
L557:
  br label %L559
L559:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t49)  ; arithmetic overflow
  unreachable
L558:
  %t53 = icmp sge i32 %t47, 1
  %t54 = icmp sle i32 %t47, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L561, label %L560, !prof !1
L560:
  br label %L559  ; bound check
L561:
  store i32 %t47, ptr %__frame.next_s11954  ; assignment
  ; -- back to loop header
  br label %L546
  ; -- END LOOP (L548)
L548:
  ret void
}


; ============================================================
; PROCEDURE Expect (nested)
  ; [sparrow-json.adb:58:7]
; ============================================================
define internal void @expect_s11959(ptr %__parent_frame, i8 %p0) {
entry:
  %symbol_s11960 = alloca i8
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.failed_s11955 = getelementptr i8, ptr %__parent_frame, i64 44
  store i8 %p0, ptr %symbol_s11960
  ; [sparrow-json.adb:60:10]
  ; IF statement
  ; -- evaluate condition
  %t5 = call i8 @at_end_s11956(ptr %__parent_frame)
  %t6 = icmp ne i8 %t5, 0
  br label %Lorelse_check567
Lorelse_check567:
  br i1 %t6, label %Lorelse_done566, label %Lorelse_right565
Lorelse_right565:
  %t7 = call i8 @current_s11957(ptr %__parent_frame)
  %t8 = load i8, ptr %symbol_s11960
  %t9 = icmp ne i8 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_merge568
Lorelse_merge568:
  br label %Lorelse_done566
Lorelse_done566:
  %t12 = phi i1 [ true, %Lorelse_check567 ], [ %t11, %Lorelse_merge568 ]
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L569, label %L570  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L569:
  ; [sparrow-json.adb:61:13]
  ; ASSIGN Failed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %__frame.failed_s11955  ; assignment
  br label %L564
L570:
  ; -- ELSE branch
  ; [sparrow-json.adb:63:13]
  ; ASSIGN Next :=
  %t17 = load i32, ptr %__frame.next_s11954
  %t18 = add i32 0, 1
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t17, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L571, label %L572, !prof !0
L571:
  br label %L573
L573:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; arithmetic overflow
  unreachable
L572:
  %t27 = icmp sge i32 %t21, 1
  %t28 = icmp sle i32 %t21, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L575, label %L574, !prof !1
L574:
  br label %L573  ; bound check
L575:
  store i32 %t21, ptr %__frame.next_s11954  ; assignment
  br label %L564
  ; -- END IF
L564:
  ret void
}


; ============================================================
; FUNCTION Sizes_Hold (nested)
  ; [sparrow-json.adb:49:7]
; ============================================================
define internal i8 @sizes_hold_s11958(ptr %__parent_frame) inlinehint {
entry:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s11950 = load ptr, ptr %t5
  %__frame.source_s11951 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  ; [sparrow-json.adb:52:43]
  ; RETURN from Sizes_Hold
  %t7 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t11 = add i32 0, 1
  %t12 = icmp sge i32 %a1.first, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_check580
Landthen_check580:
  br i1 %t14, label %Landthen_right578, label %Landthen_done579
Landthen_right578:
  %t16 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.bounds.17 = extractvalue {ptr, ptr} %t16, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = add i32 0, 2147483647  ; Last'LAST
  %t21 = icmp slt i32 %a1.last, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_merge581
Landthen_merge581:
  br label %Landthen_done579
Landthen_done579:
  %t24 = phi i1 [ false, %Landthen_check580 ], [ %t23, %Landthen_merge581 ]
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check584
Landthen_check584:
  br i1 %t26, label %Landthen_right582, label %Landthen_done583
Landthen_right582:
  %t28 = getelementptr i8, ptr %__frame.this_s11950, i64 4  ; field
  %t29 = load i32, ptr %t28  ; .Text_Capacity
  %t30 = add i32 0, 2147483647  ; Last'LAST
  %t31 = icmp slt i32 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_merge585
Landthen_merge585:
  br label %Landthen_done583
Landthen_done583:
  %t34 = phi i1 [ false, %Landthen_check584 ], [ %t33, %Landthen_merge585 ]
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Landthen_check588
Landthen_check588:
  br i1 %t36, label %Landthen_right586, label %Landthen_done587
Landthen_right586:
  %t38 = getelementptr i8, ptr %__frame.this_s11950, i64 28  ; field
  %t39 = load i32, ptr %t38  ; .Node_Total
  %t41 = getelementptr i8, ptr %__frame.this_s11950, i64 0  ; field
  %t42 = load i32, ptr %t41  ; .Node_Capacity
  %t43 = icmp sle i32 %t39, %t42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_merge589
Landthen_merge589:
  br label %Landthen_done587
Landthen_done587:
  %t46 = phi i1 [ false, %Landthen_check588 ], [ %t45, %Landthen_merge589 ]
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_check592
Landthen_check592:
  br i1 %t48, label %Landthen_right590, label %Landthen_done591
Landthen_right590:
  %t50 = getelementptr i8, ptr %__frame.this_s11950, i64 0
  %t51 = load i32, ptr %t50  ; instance discriminant
  %t52 = sext i32 %t51 to i64
  %t53 = getelementptr i8, ptr %__frame.this_s11950, i64 4
  %t54 = load i32, ptr %t53  ; instance discriminant
  %t55 = sext i32 %t54 to i64
  %t58 = add i64 0, 4
  %t60 = add i64 %t58, 4
  %t62 = add i64 %t60, 16
  %t64 = add i64 %t62, 4
  %t67 = sext i64 1 to i128
  %t68 = sext i64 %t55 to i128
  %t69 = sub i128 %t68, %t67
  %t70 = add i128 %t69, 1
  %t71 = icmp sgt i128 %t67, %t68
  %t72 = select i1 %t71, i128 0, i128 %t70
  %t73 = trunc i128 %t72 to i64
  %t74 = mul i64 1, %t73
  %t75 = add i64 %t64, %t74
  %t76 = getelementptr i8, ptr %__frame.this_s11950, i64 %t75  ; placed field
  %t77 = load i32, ptr %t76  ; .Text_Length
  %t79 = getelementptr i8, ptr %__frame.this_s11950, i64 4  ; field
  %t80 = load i32, ptr %t79  ; .Text_Capacity
  %t81 = icmp sle i32 %t77, %t80
  %t82 = zext i1 %t81 to i8
  %t83 = icmp ne i8 %t82, 0
  br label %Landthen_merge593
Landthen_merge593:
  br label %Landthen_done591
Landthen_done591:
  %t84 = phi i1 [ false, %Landthen_check592 ], [ %t83, %Landthen_merge593 ]
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_check596
Landthen_check596:
  br i1 %t86, label %Landthen_right594, label %Landthen_done595
Landthen_right594:
  %t87 = load i32, ptr %__frame.next_s11954
  %t89 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.bounds.90 = extractvalue {ptr, ptr} %t89, 1
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.90, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = add i32 0, 1
  %t95 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.92, i32 %t93)
  %t96 = extractvalue {i32, i1} %t95, 0
  %t97 = extractvalue {i32, i1} %t95, 1
  br i1 %t97, label %L597, label %L598, !prof !0
L597:
  br label %L599
L599:
  %t98 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t98)  ; arithmetic overflow
  unreachable
L598:
  %t99 = icmp sle i32 %t87, %t96
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Landthen_merge600
Landthen_merge600:
  br label %Landthen_done595
Landthen_done595:
  %t102 = phi i1 [ false, %Landthen_check596 ], [ %t101, %Landthen_merge600 ]
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br label %Landthen_check603
Landthen_check603:
  br i1 %t104, label %Landthen_right601, label %Landthen_done602
Landthen_right601:
  %t105 = load i32, ptr %__frame.next_s11954
  %t107 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.bounds.108 = extractvalue {ptr, ptr} %t107, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %t111 = icmp sge i32 %t105, %a1.first.110
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br label %Landthen_merge604
Landthen_merge604:
  br label %Landthen_done602
Landthen_done602:
  %t114 = phi i1 [ false, %Landthen_check603 ], [ %t113, %Landthen_merge604 ]
  %t115 = zext i1 %t114 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t115
}


; ============================================================
; FUNCTION Current (nested)
  ; [sparrow-json.adb:42:7]
; ============================================================
define internal i8 @current_s11957(ptr %__parent_frame) inlinehint {
entry:
  %__frame.source_s11951 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  ; [sparrow-json.adb:42:47]
  ; RETURN from Current
  ; apply Source (symbol)
  %t5 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = load i32, ptr %__frame.next_s11954
  %a.last = sext i32 %t12 to i64
  %t14 = sext i32 %a1.first to i64
  %t15 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t14  ; index - first
  %t17 = sub i64 %t15, %t14
  %t18 = add i64 %t17, 1
  %t19 = icmp slt i64 %t18, 1
  %index.room = select i1 %t19, i64 0, i64 %t18  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L607, label %L608, !prof !0
L607:
  br label %L609
L609:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; index check failed
  unreachable
L608:
  %t23 = sext i32 %t12 to i64
  %t24 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t23, %t24  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  ret i8 %a.elt
}


; ============================================================
; FUNCTION At_End (nested)
  ; [sparrow-json.adb:36:7]
; ============================================================
define internal i8 @at_end_s11956(ptr %__parent_frame) inlinehint nounwind uwtable {
entry:
  %__frame.source_s11951 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.next_s11954 = getelementptr i8, ptr %__parent_frame, i64 40
  ; [sparrow-json.adb:36:47]
  ; RETURN from At_End
  %t5 = load i32, ptr %__frame.next_s11954
  %t7 = load {ptr, ptr}, ptr %__frame.source_s11951
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t11 = icmp sgt i32 %t5, %a1.last
  %t12 = zext i1 %t11 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t12
}


; ============================================================
; FUNCTION Exists
  ; [sparrow-json.adb:484:4]
; ============================================================
define i8 @sparrow__json__exists_s3676453575(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint nounwind uwtable {
entry:
  %item_s12002 = alloca i32
  %this_s12001 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12002
  ; [sparrow-json.adb:485:56]
  ; RETURN from Exists
  %t5 = load i32, ptr %item_s12002, !range !7
  %t7 = icmp ne i32 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Landthen_check616
Landthen_check616:
  br i1 %t9, label %Landthen_right614, label %Landthen_done615
Landthen_right614:
  %t10 = load i32, ptr %item_s12002, !range !7
  %t12 = getelementptr i8, ptr %this_s12001, i64 28  ; field
  %t13 = load i32, ptr %t12  ; .Node_Total
  %t14 = icmp sle i32 %t10, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br label %Landthen_merge617
Landthen_merge617:
  br label %Landthen_done615
Landthen_done615:
  %t17 = phi i1 [ false, %Landthen_check616 ], [ %t16, %Landthen_merge617 ]
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_check620
Landthen_check620:
  br i1 %t19, label %Landthen_right618, label %Landthen_done619
Landthen_right618:
  %t20 = load i32, ptr %item_s12002, !range !7
  %t22 = getelementptr i8, ptr %this_s12001, i64 0  ; field
  %t23 = load i32, ptr %t22  ; .Node_Capacity
  %t24 = icmp sle i32 %t20, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_merge621
Landthen_merge621:
  br label %Landthen_done619
Landthen_done619:
  %t27 = phi i1 [ false, %Landthen_check620 ], [ %t26, %Landthen_merge621 ]
  %t28 = zext i1 %t27 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t28
}


; ============================================================
; FUNCTION Text_Of
  ; [sparrow-json.adb:492:4]
; ============================================================
define {ptr, ptr} @sparrow__json__text_of_s2728905490(ptr nonnull readonly nocapture %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.101 = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12004 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12005 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-json.adb:493:7]
  ; RETURN from Text_Of
  ; [sparrow-json.adb:493:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %item_s12005, i64 4  ; field
  %t7 = load i32, ptr %t6  ; .Last
  %t9 = getelementptr i8, ptr %item_s12005, i64 0  ; field
  %t10 = load i32, ptr %t9  ; .First
  %t11 = icmp slt i32 %t7, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check627
Lorelse_check627:
  br i1 %t13, label %Lorelse_done626, label %Lorelse_right625
Lorelse_right625:
  %t15 = getelementptr i8, ptr %item_s12005, i64 4  ; field
  %t16 = load i32, ptr %t15  ; .Last
  %t18 = getelementptr i8, ptr %this_s12004, i64 0
  %t19 = load i32, ptr %t18  ; instance discriminant
  %t20 = sext i32 %t19 to i64
  %t21 = getelementptr i8, ptr %this_s12004, i64 4
  %t22 = load i32, ptr %t21  ; instance discriminant
  %t23 = sext i32 %t22 to i64
  %t26 = add i64 0, 4
  %t28 = add i64 %t26, 4
  %t30 = add i64 %t28, 16
  %t32 = add i64 %t30, 4
  %t35 = sext i64 1 to i128
  %t36 = sext i64 %t23 to i128
  %t37 = sub i128 %t36, %t35
  %t38 = add i128 %t37, 1
  %t39 = icmp sgt i128 %t35, %t36
  %t40 = select i1 %t39, i128 0, i128 %t38
  %t41 = trunc i128 %t40 to i64
  %t42 = mul i64 1, %t41
  %t43 = add i64 %t32, %t42
  %t44 = getelementptr i8, ptr %this_s12004, i64 %t43  ; placed field
  %t45 = load i32, ptr %t44  ; .Text_Length
  %t46 = icmp sgt i32 %t16, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Lorelse_merge628
Lorelse_merge628:
  br label %Lorelse_done626
Lorelse_done626:
  %t49 = phi i1 [ true, %Lorelse_check627 ], [ %t48, %Lorelse_merge628 ]
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br label %Lorelse_check631
Lorelse_check631:
  br i1 %t51, label %Lorelse_done630, label %Lorelse_right629
Lorelse_right629:
  %t53 = getelementptr i8, ptr %item_s12005, i64 4  ; field
  %t54 = load i32, ptr %t53  ; .Last
  %t56 = getelementptr i8, ptr %this_s12004, i64 4  ; field
  %t57 = load i32, ptr %t56  ; .Text_Capacity
  %t58 = icmp sgt i32 %t54, %t57
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br label %Lorelse_merge632
Lorelse_merge632:
  br label %Lorelse_done630
Lorelse_done630:
  %t61 = phi i1 [ true, %Lorelse_check631 ], [ %t60, %Lorelse_merge632 ]
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L633, label %L634  ; IF expression condition
L633:
  %t64 = getelementptr [0 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  br label %L635
L635:
  br label %L624
L634:
  %t68 = getelementptr i8, ptr %this_s12004, i64 32  ; field
  %t71 = getelementptr i8, ptr %this_s12004, i64 4  ; field
  %t72 = load i32, ptr %t71  ; .Text_Capacity
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t72, ptr %a1.last.addr
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat.76, 0
  %a.bounds = extractvalue {ptr, ptr} %fat.76, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.81
  %t84 = getelementptr i8, ptr %item_s12005, i64 0  ; field
  %t85 = load i32, ptr %t84  ; .First
  %t87 = getelementptr i8, ptr %item_s12005, i64 4  ; field
  %t88 = load i32, ptr %t87  ; .Last
  %t89 = icmp slt i32 %t85, %a1.first
  %t90 = icmp sgt i32 %t85, %a1.last
  %t91 = or i1 %t89, %t90
  %t92 = icmp slt i32 %t88, %a1.first
  %t93 = or i1 %t91, %t92
  %t94 = icmp sgt i32 %t88, %a1.last
  %t95 = or i1 %t93, %t94
  %t96 = icmp sle i32 %t85, %t88
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L636, label %L637, !prof !0
L636:
  br label %L638
L638:
  %t98 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t98)  ; slice bound outside array
  unreachable
L637:
  %t99 = sub i32 %t85, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t99  ; &A (slice'FIRST)
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.slot.101, i32 0
  store i32 %t85, ptr %a1.first.addr.102
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.slot.101, i32 1
  store i32 %t88, ptr %a1.last.addr.103
  %fat.data.104 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.105 = insertvalue {ptr, ptr} %fat.data.104, ptr %a.bounds.slot.101, 1
  br label %L639
L639:
  br label %L624
L624:
  %t106 = phi {ptr, ptr} [ %fat, %L635 ], [ %fat.105, %L639 ]
  %a.data.107 = extractvalue {ptr, ptr} %t106, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t113 = sext i32 %a1.first.110 to i64
  %t114 = sext i32 %a1.last.112 to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %t119 = mul i64 %t118, 1
  %a.block.bytes = add i64 %t119, 8  ; bounds and elements together
  %a.bounds.121 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.122 = getelementptr i8, ptr %a.bounds.121, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.121, ptr %a.bounds.108, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.122, ptr %a.data.107, i64 %t119, i1 false)
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %a.data.122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr %a.bounds.121, 1
  ret {ptr, ptr} %fat.124
}


; ============================================================
; FUNCTION Kind_Of
  ; [sparrow-json.adb:503:4]
; ============================================================
define i8 @sparrow__json__kind_of_s2843593631(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %item_s12007 = alloca i32
  %this_s12006 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12007
  ; [sparrow-json.adb:504:7]
  ; RETURN from Kind_Of
  ; [sparrow-json.adb:504:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Exists (function)
  %t6 = load i32, ptr %item_s12007, !range !7
  %t7 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12006, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L643, label %L644  ; IF expression condition
L643:
  %t10 = getelementptr i8, ptr %this_s12006, i64 12  ; field
  %t11 = load {ptr, ptr}, ptr %t10  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L645, label %L646, !prof !0
L645:
  br label %L647
L647:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access check (null dereference)
  unreachable
L646:
  %t20 = load i32, ptr %item_s12007, !range !7
  %a.last = sext i32 %t20 to i64
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t22  ; index - first
  %t25 = sub i64 %t23, %t22
  %t26 = add i64 %t25, 1
  %t27 = icmp slt i64 %t26, 1
  %index.room = select i1 %t27, i64 0, i64 %t26  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L648, label %L649, !prof !0
L648:
  br label %L647  ; index check failed
L649:
  %t30 = sext i32 %t20 to i64
  %t31 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t30, %t31  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t34 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t35 = load i8, ptr %t34  ; .Of_Kind
  br label %L650
L650:
  br label %L642
L644:
  br label %L651
L651:
  br label %L642
L642:
  %t37 = phi i8 [ %t35, %L650 ], [ 0, %L651 ]
  ret i8 %t37
}


; ============================================================
; FUNCTION Value
  ; [sparrow-json.adb:512:4]
; ============================================================
define {ptr, ptr} @sparrow__json__value_s3969430348(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %item_s12009 = alloca i32
  %this_s12008 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12009
  ; [sparrow-json.adb:513:7]
  ; RETURN from Value
  ; [sparrow-json.adb:513:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Exists (function)
  %t6 = load i32, ptr %item_s12009, !range !7
  %t7 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12008, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L655, label %L656  ; IF expression condition
L655:
  ; apply Str_UTF8 (type conversion)
  ; apply Text_Of (function)
  %t11 = getelementptr i8, ptr %this_s12008, i64 12  ; field
  %t12 = load {ptr, ptr}, ptr %t11  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = icmp eq ptr %a.data, null
  br i1 %t19, label %L657, label %L658, !prof !0
L657:
  br label %L659
L659:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L658:
  %t21 = load i32, ptr %item_s12009, !range !7
  %a.last = sext i32 %t21 to i64
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t23  ; index - first
  %t26 = sub i64 %t24, %t23
  %t27 = add i64 %t26, 1
  %t28 = icmp slt i64 %t27, 1
  %index.room = select i1 %t28, i64 0, i64 %t27  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L660, label %L661, !prof !0
L660:
  br label %L659  ; index check failed
L661:
  %t31 = sext i32 %t21 to i64
  %t32 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t31, %t32  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t35 = getelementptr i8, ptr %a.elt.addr, i64 9  ; field
  %t36 = call {ptr, ptr} @sparrow__json__text_of_s2728905490(ptr %this_s12008, ptr %t35)
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %t44 = icmp sle i32 %a1.first.39, %a1.last.41
  %t45 = icmp slt i32 %a1.first.39, 1
  %t46 = icmp sgt i32 %a1.first.39, 2147483647
  %t47 = or i1 %t45, %t46  ; low bound outside index subtype
  %t48 = icmp slt i32 %a1.last.41, 1
  %t49 = icmp sgt i32 %a1.last.41, 2147483647
  %t50 = or i1 %t48, %t49  ; high bound outside index subtype
  %t51 = or i1 %t47, %t50
  %t52 = and i1 %t44, %t51  ; non-null dim bound outside index subtype
  br i1 %t52, label %L662, label %L663, !prof !0
L662:
  br label %L659  ; array bound outside target index subtype
L663:
  br label %L664
L664:
  br label %L654
L656:
  %t53 = getelementptr [0 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  br label %L665
L665:
  br label %L654
L654:
  %t56 = phi {ptr, ptr} [ %t36, %L664 ], [ %fat, %L665 ]
  %a.data.57 = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = sext i32 %a1.first.60 to i64
  %t64 = sext i32 %a1.last.62 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = mul i64 %t68, 1
  %a.block.bytes = add i64 %t69, 8  ; bounds and elements together
  %a.bounds.71 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.72 = getelementptr i8, ptr %a.bounds.71, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.71, ptr %a.bounds.58, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.72, ptr %a.data.57, i64 %t69, i1 false)
  %fat.data.73 = insertvalue {ptr, ptr} undef, ptr %a.data.72, 0
  %fat.74 = insertvalue {ptr, ptr} %fat.data.73, ptr %a.bounds.71, 1
  ret {ptr, ptr} %fat.74
}


; ============================================================
; FUNCTION Name
  ; [sparrow-json.adb:519:4]
; ============================================================
define {ptr, ptr} @sparrow__json__name_s3969430348(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %item_s12011 = alloca i32
  %this_s12010 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12011
  ; [sparrow-json.adb:520:7]
  ; RETURN from Name
  ; [sparrow-json.adb:520:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Exists (function)
  %t6 = load i32, ptr %item_s12011, !range !7
  %t7 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12010, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L669, label %L670  ; IF expression condition
L669:
  ; apply Str_UTF8 (type conversion)
  ; apply Text_Of (function)
  %t11 = getelementptr i8, ptr %this_s12010, i64 12  ; field
  %t12 = load {ptr, ptr}, ptr %t11  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = icmp eq ptr %a.data, null
  br i1 %t19, label %L671, label %L672, !prof !0
L671:
  br label %L673
L673:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L672:
  %t21 = load i32, ptr %item_s12011, !range !7
  %a.last = sext i32 %t21 to i64
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t23  ; index - first
  %t26 = sub i64 %t24, %t23
  %t27 = add i64 %t26, 1
  %t28 = icmp slt i64 %t27, 1
  %index.room = select i1 %t28, i64 0, i64 %t27  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L674, label %L675, !prof !0
L674:
  br label %L673  ; index check failed
L675:
  %t31 = sext i32 %t21 to i64
  %t32 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t31, %t32  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t35 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  %t36 = call {ptr, ptr} @sparrow__json__text_of_s2728905490(ptr %this_s12010, ptr %t35)
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %t44 = icmp sle i32 %a1.first.39, %a1.last.41
  %t45 = icmp slt i32 %a1.first.39, 1
  %t46 = icmp sgt i32 %a1.first.39, 2147483647
  %t47 = or i1 %t45, %t46  ; low bound outside index subtype
  %t48 = icmp slt i32 %a1.last.41, 1
  %t49 = icmp sgt i32 %a1.last.41, 2147483647
  %t50 = or i1 %t48, %t49  ; high bound outside index subtype
  %t51 = or i1 %t47, %t50
  %t52 = and i1 %t44, %t51  ; non-null dim bound outside index subtype
  br i1 %t52, label %L676, label %L677, !prof !0
L676:
  br label %L673  ; array bound outside target index subtype
L677:
  br label %L678
L678:
  br label %L668
L670:
  %t53 = getelementptr [0 x i8], ptr @.str6, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd6, 1
  br label %L679
L679:
  br label %L668
L668:
  %t56 = phi {ptr, ptr} [ %t36, %L678 ], [ %fat, %L679 ]
  %a.data.57 = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = sext i32 %a1.first.60 to i64
  %t64 = sext i32 %a1.last.62 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = mul i64 %t68, 1
  %a.block.bytes = add i64 %t69, 8  ; bounds and elements together
  %a.bounds.71 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.72 = getelementptr i8, ptr %a.bounds.71, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.71, ptr %a.bounds.58, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.72, ptr %a.data.57, i64 %t69, i1 false)
  %fat.data.73 = insertvalue {ptr, ptr} undef, ptr %a.data.72, 0
  %fat.74 = insertvalue {ptr, ptr} %fat.data.73, ptr %a.bounds.71, 1
  ret {ptr, ptr} %fat.74
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-json.adb:526:4]
; ============================================================
define i8 @sparrow__json__boolean_value_s3676453575(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %item_s12013 = alloca i32
  %this_s12012 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12013
  ; [sparrow-json.adb:526:104]
  ; RETURN from Boolean_Value
  ; apply Kind_Of (function)
  %t6 = load i32, ptr %item_s12013, !range !7
  %t7 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12012, i32 %t6)
  %t9 = icmp eq i8 %t7, 1
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; PROCEDURE Get_Integer
  ; [sparrow-json.adb:532:4]
; ============================================================
define void @sparrow__json__get_integer_s2198352556(ptr nonnull readonly nocapture %p0, i32 %p1, ptr nonnull noalias dereferenceable(8) %p2, ptr nonnull noalias dereferenceable(1) %p3) {
entry:
  %item_s12015 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %t43 = alloca i64  ; copy-in/copy-out temp
  %t46 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L683, label %L682, !prof !1  ; stack extent probe
L682:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L683
L683:
  %this_s12014 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12015
  %value_s12016 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %valid_s12017 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-json.adb:534:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind_Of (function)
  %t8 = load i32, ptr %item_s12015, !range !7
  %t9 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12014, i32 %t8)
  %t11 = icmp eq i8 %t9, 3
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L685, label %L686  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L685:
  ; [sparrow-json.adb:535:10]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  ; apply Text_Of (function)
  %t16 = getelementptr i8, ptr %this_s12014, i64 12  ; field
  %t17 = load {ptr, ptr}, ptr %t16  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t17, 0
  %a.bounds = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t24 = icmp eq ptr %a.data, null
  br i1 %t24, label %L687, label %L688, !prof !0
L687:
  br label %L689
L689:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; access check (null dereference)
  unreachable
L688:
  %t26 = load i32, ptr %item_s12015, !range !7
  %a.last = sext i32 %t26 to i64
  %t28 = sext i32 %a1.first to i64
  %t29 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t28  ; index - first
  %t31 = sub i64 %t29, %t28
  %t32 = add i64 %t31, 1
  %t33 = icmp slt i64 %t32, 1
  %index.room = select i1 %t33, i64 0, i64 %t32  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L690, label %L691, !prof !0
L690:
  br label %L689  ; index check failed
L691:
  %t36 = sext i32 %t26 to i64
  %t37 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t36, %t37  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t40 = getelementptr i8, ptr %a.elt.addr, i64 9  ; field
  %t41 = call {ptr, ptr} @sparrow__json__text_of_s2728905490(ptr %this_s12014, ptr %t40)
  %t44 = load i64, ptr %value_s12016
  store i64 %t44, ptr %t43  ; copy-in
  %t47 = load i8, ptr %valid_s12017
  store i8 %t47, ptr %t46  ; copy-in
  call void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %t41, ptr %t43, ptr %t46)
  %t48 = load i64, ptr %t43  ; copy-out
  store i64 %t48, ptr %value_s12016  ; OUT param copy-back
  %t49 = load i8, ptr %t46  ; copy-out
  %t52 = sext i8 %t49 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 1
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L693, label %L692, !prof !1
L692:
  br label %L689  ; bound check
L693:
  store i8 %t49, ptr %valid_s12017  ; OUT param copy-back
  br label %L684
L686:
  ; -- ELSE branch
  ; [sparrow-json.adb:537:10]
  ; ASSIGN Value :=
  %t56 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t58 = sext i32 %t56 to i64
  store i64 %t58, ptr %value_s12016  ; assignment
  ; [sparrow-json.adb:538:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12017  ; assignment
  br label %L684
  ; -- END IF
L684:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Convert
  ; [sparrow-json.adb:549:4]
; ============================================================
define void @sparrow__json__convert_s3439442562({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) personality ptr @__ada_personality {
entry:
  %image_s12019 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t8 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L695, label %L694, !prof !1  ; stack extent probe
L694:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L695
L695:
  store {ptr, ptr} %p0, ptr %image_s12019
  %value_s12020 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12021 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; -- setup exception handler for statement part
  %t7 = call ptr @__ada_master_current()
  store ptr %t7, ptr %t8
  br label %L697
L699:
  %t9 = load ptr, ptr %t8
  call void @__ada_master_unwind(ptr %t9)
  br label %L698
L697:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-json.adb:551:7]
  ; ASSIGN Value :=
  ; apply To_String (function)
  %t11 = load {ptr, ptr}, ptr %image_s12019
  %t12 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t11)
          to label %L701 unwind label %L700
L701:
  %t13 = invoke double @__ada_float_value({ptr, ptr} %t12)
          to label %L702 unwind label %L700
L702:
  store double %t13, ptr %value_s12020  ; assignment
  ; [sparrow-json.adb:552:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12021  ; assignment
  ; -- normal exit: leave the protected frame
  br label %L696
L700:
  %t17 = landingpad { ptr, i32 }
          cleanup
  br label %L699
L698:
  ; -- EXCEPTION handler entry (L698)
  %t18 = call i64 @__ada_current_exception()
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = icmp eq i64 %t18, %t19
  br i1 %t20, label %L704, label %L703
L704:
  ; [sparrow-json.adb:555:10]
  ; ASSIGN Value :=
  store double 0x0000000000000000, ptr %value_s12020  ; assignment
  ; [sparrow-json.adb:556:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12021  ; assignment
  br label %L696
L703:
  call void @__ada_reraise()
  unreachable
L696:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Get_Float
  ; [sparrow-json.adb:559:4]
; ============================================================
define void @sparrow__json__get_float_s3279158819(ptr nonnull readonly nocapture %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %item_s12023 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %t103 = alloca double  ; copy-in/copy-out temp
  %t106 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L706, label %L705, !prof !1  ; stack extent probe
L705:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L706
L706:
  %this_s12022 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12023
  %value_s12024 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %valid_s12025 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-json.adb:560:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind_Of (function)
  %t8 = load i32, ptr %item_s12023, !range !7
  %t9 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12022, i32 %t8)
  %t11 = icmp eq i8 %t9, 3
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Landthen_check710
Landthen_check710:
  br i1 %t13, label %Landthen_right708, label %Landthen_done709
Landthen_right708:
  %t15 = getelementptr i8, ptr %this_s12022, i64 12  ; field
  %t16 = load {ptr, ptr}, ptr %t15  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = icmp eq ptr %a.data, null
  br i1 %t23, label %L711, label %L712, !prof !0
L711:
  br label %L713
L713:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; access check (null dereference)
  unreachable
L712:
  %t25 = load i32, ptr %item_s12023, !range !7
  %a.last = sext i32 %t25 to i64
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t27  ; index - first
  %t30 = sub i64 %t28, %t27
  %t31 = add i64 %t30, 1
  %t32 = icmp slt i64 %t31, 1
  %index.room = select i1 %t32, i64 0, i64 %t31  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L714, label %L715, !prof !0
L714:
  br label %L713  ; index check failed
L715:
  %t35 = sext i32 %t25 to i64
  %t36 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t35, %t36  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t39 = getelementptr i8, ptr %a.elt.addr, i64 9  ; field
  %t40 = getelementptr i8, ptr %t39, i64 0  ; field
  %t41 = load i32, ptr %t40  ; .First
  %t43 = getelementptr i8, ptr %this_s12022, i64 12  ; field
  %t44 = load {ptr, ptr}, ptr %t43  ; .Nodes
  %a.data.45 = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %t51 = icmp eq ptr %a.data.45, null
  br i1 %t51, label %L716, label %L717, !prof !0
L716:
  br label %L713  ; access check (null dereference)
L717:
  %t52 = load i32, ptr %item_s12023, !range !7
  %a.last.53 = sext i32 %t52 to i64
  %t54 = sext i32 %a1.first.48 to i64
  %t55 = sext i32 %a1.last.50 to i64
  %index.offset.56 = sub i64 %a.last.53, %t54  ; index - first
  %t57 = sub i64 %t55, %t54
  %t58 = add i64 %t57, 1
  %t59 = icmp slt i64 %t58, 1
  %index.room.60 = select i1 %t59, i64 0, i64 %t58  ; the elements
  %index.outside.61 = icmp uge i64 %index.offset.56, %index.room.60
  br i1 %index.outside.61, label %L718, label %L719, !prof !0
L718:
  br label %L713  ; index check failed
L719:
  %t62 = sext i32 %t52 to i64
  %t63 = sext i32 %a1.first.48 to i64
  %elt.offset.64 = sub nsw i64 %t62, %t63  ; index - A'FIRST
  %a.elt.addr.65 = getelementptr inbounds [25 x i8], ptr %a.data.45, i64 %elt.offset.64  ; &A (I) (composite component)
  %t66 = getelementptr i8, ptr %a.elt.addr.65, i64 9  ; field
  %t67 = getelementptr i8, ptr %t66, i64 4  ; field
  %t68 = load i32, ptr %t67  ; .Last
  %t69 = icmp sle i32 %t41, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Landthen_merge720
Landthen_merge720:
  br label %Landthen_done709
Landthen_done709:
  %t72 = phi i1 [ false, %Landthen_check710 ], [ %t71, %Landthen_merge720 ]
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L721, label %L722  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L721:
  ; [sparrow-json.adb:562:10]
  ; CALL Convert
  ; apply Convert (procedure)
  ; apply Text_Of (function)
  %t77 = getelementptr i8, ptr %this_s12022, i64 12  ; field
  %t78 = load {ptr, ptr}, ptr %t77  ; .Nodes
  %a.data.79 = extractvalue {ptr, ptr} %t78, 0
  %a.bounds.80 = extractvalue {ptr, ptr} %t78, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t85 = icmp eq ptr %a.data.79, null
  br i1 %t85, label %L723, label %L724, !prof !0
L723:
  br label %L713  ; access check (null dereference)
L724:
  %t86 = load i32, ptr %item_s12023, !range !7
  %a.last.87 = sext i32 %t86 to i64
  %t88 = sext i32 %a1.first.82 to i64
  %t89 = sext i32 %a1.last.84 to i64
  %index.offset.90 = sub i64 %a.last.87, %t88  ; index - first
  %t91 = sub i64 %t89, %t88
  %t92 = add i64 %t91, 1
  %t93 = icmp slt i64 %t92, 1
  %index.room.94 = select i1 %t93, i64 0, i64 %t92  ; the elements
  %index.outside.95 = icmp uge i64 %index.offset.90, %index.room.94
  br i1 %index.outside.95, label %L725, label %L726, !prof !0
L725:
  br label %L713  ; index check failed
L726:
  %t96 = sext i32 %t86 to i64
  %t97 = sext i32 %a1.first.82 to i64
  %elt.offset.98 = sub nsw i64 %t96, %t97  ; index - A'FIRST
  %a.elt.addr.99 = getelementptr inbounds [25 x i8], ptr %a.data.79, i64 %elt.offset.98  ; &A (I) (composite component)
  %t100 = getelementptr i8, ptr %a.elt.addr.99, i64 9  ; field
  %t101 = call {ptr, ptr} @sparrow__json__text_of_s2728905490(ptr %this_s12022, ptr %t100)
  %t104 = load double, ptr %value_s12024
  store double %t104, ptr %t103  ; copy-in
  %t107 = load i8, ptr %valid_s12025
  store i8 %t107, ptr %t106  ; copy-in
  call void @sparrow__json__convert_s3439442562({ptr, ptr} %t101, ptr %t103, ptr %t106)
  %t108 = load double, ptr %t103  ; copy-out
  store double %t108, ptr %value_s12024  ; OUT param copy-back
  %t109 = load i8, ptr %t106  ; copy-out
  %t112 = sext i8 %t109 to i32
  %t113 = icmp sge i32 %t112, 0
  %t114 = icmp sle i32 %t112, 1
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L728, label %L727, !prof !1
L727:
  br label %L713  ; bound check
L728:
  store i8 %t109, ptr %valid_s12025  ; OUT param copy-back
  ; [sparrow-json.adb:563:10]
  ; IF statement
  ; -- evaluate condition
  %t116 = load i8, ptr %valid_s12025
  %t118 = icmp ne i8 %t116, 0
  %t119 = xor i1 %t118, 1
  %t117 = zext i1 %t119 to i8
  %t120 = icmp ne i8 %t117, 0
  br i1 %t120, label %L730, label %L731  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L730:
  ; [sparrow-json.adb:564:13]
  ; ASSIGN Value :=
  store double 0x0000000000000000, ptr %value_s12024  ; assignment
  br label %L729
L731:
  br label %L729
  ; -- END IF
L729:
  br label %L707
L722:
  ; -- ELSE branch
  ; [sparrow-json.adb:567:10]
  ; ASSIGN Value :=
  store double 0x0000000000000000, ptr %value_s12024  ; assignment
  ; [sparrow-json.adb:568:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12025  ; assignment
  br label %L707
  ; -- END IF
L707:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION First_Child
  ; [sparrow-json.adb:577:4]
; ============================================================
define i32 @sparrow__json__first_child_s3434965801(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %item_s12027 = alloca i32
  %this_s12026 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12027
  ; [sparrow-json.adb:578:7]
  ; RETURN from First_Child
  ; [sparrow-json.adb:578:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Exists (function)
  %t6 = load i32, ptr %item_s12027, !range !7
  %t7 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12026, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check737
Landthen_check737:
  br i1 %t8, label %Landthen_right735, label %Landthen_done736
Landthen_right735:
  %t10 = getelementptr i8, ptr %this_s12026, i64 12  ; field
  %t11 = load {ptr, ptr}, ptr %t10  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L738, label %L739, !prof !0
L738:
  br label %L740
L740:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access check (null dereference)
  unreachable
L739:
  %t20 = load i32, ptr %item_s12027, !range !7
  %a.last = sext i32 %t20 to i64
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t22  ; index - first
  %t25 = sub i64 %t23, %t22
  %t26 = add i64 %t25, 1
  %t27 = icmp slt i64 %t26, 1
  %index.room = select i1 %t27, i64 0, i64 %t26  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L741, label %L742, !prof !0
L741:
  br label %L740  ; index check failed
L742:
  %t30 = sext i32 %t20 to i64
  %t31 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t30, %t31  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t34 = getelementptr i8, ptr %a.elt.addr, i64 17  ; field
  %t35 = load i32, ptr %t34  ; .First_Child
  %t36 = load i32, ptr %item_s12027, !range !7
  %t37 = icmp sgt i32 %t35, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Landthen_merge743
Landthen_merge743:
  br label %Landthen_done736
Landthen_done736:
  %t40 = phi i1 [ false, %Landthen_check737 ], [ %t39, %Landthen_merge743 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L744, label %L745  ; IF expression condition
L744:
  %t44 = getelementptr i8, ptr %this_s12026, i64 12  ; field
  %t45 = load {ptr, ptr}, ptr %t44  ; .Nodes
  %a.data.46 = extractvalue {ptr, ptr} %t45, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = icmp eq ptr %a.data.46, null
  br i1 %t52, label %L746, label %L747, !prof !0
L746:
  br label %L740  ; access check (null dereference)
L747:
  %t53 = load i32, ptr %item_s12027, !range !7
  %a.last.54 = sext i32 %t53 to i64
  %t55 = sext i32 %a1.first.49 to i64
  %t56 = sext i32 %a1.last.51 to i64
  %index.offset.57 = sub i64 %a.last.54, %t55  ; index - first
  %t58 = sub i64 %t56, %t55
  %t59 = add i64 %t58, 1
  %t60 = icmp slt i64 %t59, 1
  %index.room.61 = select i1 %t60, i64 0, i64 %t59  ; the elements
  %index.outside.62 = icmp uge i64 %index.offset.57, %index.room.61
  br i1 %index.outside.62, label %L748, label %L749, !prof !0
L748:
  br label %L740  ; index check failed
L749:
  %t63 = sext i32 %t53 to i64
  %t64 = sext i32 %a1.first.49 to i64
  %elt.offset.65 = sub nsw i64 %t63, %t64  ; index - A'FIRST
  %a.elt.addr.66 = getelementptr inbounds [25 x i8], ptr %a.data.46, i64 %elt.offset.65  ; &A (I) (composite component)
  %t67 = getelementptr i8, ptr %a.elt.addr.66, i64 17  ; field
  %t68 = load i32, ptr %t67  ; .First_Child
  br label %L750
L750:
  br label %L734
L745:
  br label %L751
L751:
  br label %L734
L734:
  %t70 = phi i32 [ %t68, %L750 ], [ 0, %L751 ]
  ret i32 %t70
}


; ============================================================
; FUNCTION Next_Sibling
  ; [sparrow-json.adb:587:4]
; ============================================================
define i32 @sparrow__json__next_sibling_s3434965801(ptr nonnull readonly nocapture %p0, i32 %p1) inlinehint {
entry:
  %item_s12029 = alloca i32
  %this_s12028 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12029
  ; [sparrow-json.adb:588:7]
  ; RETURN from Next_Sibling
  ; [sparrow-json.adb:588:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Exists (function)
  %t6 = load i32, ptr %item_s12029, !range !7
  %t7 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12028, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check757
Landthen_check757:
  br i1 %t8, label %Landthen_right755, label %Landthen_done756
Landthen_right755:
  %t10 = getelementptr i8, ptr %this_s12028, i64 12  ; field
  %t11 = load {ptr, ptr}, ptr %t10  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L758, label %L759, !prof !0
L758:
  br label %L760
L760:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; access check (null dereference)
  unreachable
L759:
  %t20 = load i32, ptr %item_s12029, !range !7
  %a.last = sext i32 %t20 to i64
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t22  ; index - first
  %t25 = sub i64 %t23, %t22
  %t26 = add i64 %t25, 1
  %t27 = icmp slt i64 %t26, 1
  %index.room = select i1 %t27, i64 0, i64 %t26  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L761, label %L762, !prof !0
L761:
  br label %L760  ; index check failed
L762:
  %t30 = sext i32 %t20 to i64
  %t31 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t30, %t31  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t34 = getelementptr i8, ptr %a.elt.addr, i64 21  ; field
  %t35 = load i32, ptr %t34  ; .Next_Sibling
  %t36 = load i32, ptr %item_s12029, !range !7
  %t37 = icmp sgt i32 %t35, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Landthen_merge763
Landthen_merge763:
  br label %Landthen_done756
Landthen_done756:
  %t40 = phi i1 [ false, %Landthen_check757 ], [ %t39, %Landthen_merge763 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L764, label %L765  ; IF expression condition
L764:
  %t44 = getelementptr i8, ptr %this_s12028, i64 12  ; field
  %t45 = load {ptr, ptr}, ptr %t44  ; .Nodes
  %a.data.46 = extractvalue {ptr, ptr} %t45, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = icmp eq ptr %a.data.46, null
  br i1 %t52, label %L766, label %L767, !prof !0
L766:
  br label %L760  ; access check (null dereference)
L767:
  %t53 = load i32, ptr %item_s12029, !range !7
  %a.last.54 = sext i32 %t53 to i64
  %t55 = sext i32 %a1.first.49 to i64
  %t56 = sext i32 %a1.last.51 to i64
  %index.offset.57 = sub i64 %a.last.54, %t55  ; index - first
  %t58 = sub i64 %t56, %t55
  %t59 = add i64 %t58, 1
  %t60 = icmp slt i64 %t59, 1
  %index.room.61 = select i1 %t60, i64 0, i64 %t59  ; the elements
  %index.outside.62 = icmp uge i64 %index.offset.57, %index.room.61
  br i1 %index.outside.62, label %L768, label %L769, !prof !0
L768:
  br label %L760  ; index check failed
L769:
  %t63 = sext i32 %t53 to i64
  %t64 = sext i32 %a1.first.49 to i64
  %elt.offset.65 = sub nsw i64 %t63, %t64  ; index - A'FIRST
  %a.elt.addr.66 = getelementptr inbounds [25 x i8], ptr %a.data.46, i64 %elt.offset.65  ; &A (I) (composite component)
  %t67 = getelementptr i8, ptr %a.elt.addr.66, i64 21  ; field
  %t68 = load i32, ptr %t67  ; .Next_Sibling
  br label %L770
L770:
  br label %L754
L765:
  br label %L771
L771:
  br label %L754
L754:
  %t70 = phi i32 [ %t68, %L770 ], [ 0, %L771 ]
  ret i32 %t70
}


; ============================================================
; FUNCTION Child_Count
  ; [sparrow-json.adb:601:4]
; ============================================================
define i32 @sparrow__json__child_count_s2242993069(ptr nonnull readonly nocapture %p0, i32 %p1) {
entry:
  %item_s12031 = alloca i32
  %child_s12032 = alloca i32
  %count_s12033 = alloca i32
  %this_s12030 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12031
  ; [sparrow-json.adb:602:7]
  ; VAR Child : i32
  ; apply First_Child (function)
  %t6 = load i32, ptr %item_s12031, !range !7
  %t7 = call i32 @sparrow__json__first_child_s3434965801(ptr %this_s12030, i32 %t6)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t7, ptr %child_s12032
  ; [sparrow-json.adb:603:7]
  ; VAR Count : i32
  %t8 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %count_s12033
  ; [sparrow-json.adb:605:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L774
  ; -- loop header (L774)
L774:
  ; -- WHILE condition
  ; apply Exists (function)
  %t11 = load i32, ptr %child_s12032, !range !7
  %t12 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12030, i32 %t11)
  %t13 = icmp ne i8 %t12, 0
  br label %Landthen_check779
Landthen_check779:
  br i1 %t13, label %Landthen_right777, label %Landthen_done778
Landthen_right777:
  %t14 = load i32, ptr %count_s12033, !range !9
  ; apply NATURAL (type conversion)
  %t15 = add i32 0, 1048576  ; Last'LAST
  ; bound check omitted: the operands confine the value to NATURAL
  %t16 = icmp slt i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Landthen_merge780
Landthen_merge780:
  br label %Landthen_done778
Landthen_done778:
  %t19 = phi i1 [ false, %Landthen_check779 ], [ %t18, %Landthen_merge780 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L775, label %L776  ; WHILE cond -> body/exit
  ; -- loop body (L775)
L775:
  ; [sparrow-json.adb:606:10]
  ; ASSIGN Count :=
  %t22 = load i32, ptr %count_s12033, !range !9
  %t23 = add i32 0, 1
  %t25 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t22, i32 %t23)
  %t26 = extractvalue {i32, i1} %t25, 0
  %t27 = extractvalue {i32, i1} %t25, 1
  br i1 %t27, label %L781, label %L782, !prof !0
L781:
  br label %L783
L783:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; arithmetic overflow
  unreachable
L782:
  %t32 = icmp sge i32 %t26, 0
  %t33 = icmp sle i32 %t26, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L785, label %L784, !prof !1
L784:
  br label %L783  ; bound check
L785:
  store i32 %t26, ptr %count_s12033  ; assignment
  ; [sparrow-json.adb:607:10]
  ; ASSIGN Child :=
  ; apply Next_Sibling (function)
  %t36 = load i32, ptr %child_s12032, !range !7
  %t37 = call i32 @sparrow__json__next_sibling_s3434965801(ptr %this_s12030, i32 %t36)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t37, ptr %child_s12032  ; assignment
  ; -- back to loop header
  br label %L774
  ; -- END LOOP (L776)
L776:
  ; [sparrow-json.adb:609:7]
  ; RETURN from Child_Count
  %t39 = load i32, ptr %count_s12033, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t39
}


; ============================================================
; FUNCTION Member
  ; [sparrow-json.adb:616:4]
; ============================================================
define i32 @sparrow__json__member_s4135874505(ptr nonnull readonly nocapture %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %object_s12035 = alloca i32
  %name_s12036 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %child_s12037 = alloca i32
  %ss.mark.21 = alloca { ptr, i64, i64 }
  %ss.mark.27 = alloca { ptr, i64, i64 }
  %t102 = alloca i1  ; whether the elements agree
  %this_s12034 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %object_s12035
  store {ptr, ptr} %p2, ptr %name_s12036
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-json.adb:617:7]
  ; VAR Child : i32
  ; [sparrow-json.adb:619:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind_Of (function)
  %t8 = load i32, ptr %object_s12035, !range !7
  %t9 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12034, i32 %t8)
  %t11 = icmp ne i8 %t9, 6
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L789, label %L790  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L789:
  ; [sparrow-json.adb:620:10]
  ; RETURN from Member
  ; bound check omitted: the operands confine the value to Node_Count
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 0
L790:
  br label %L788
  ; -- END IF
L788:
  ; [sparrow-json.adb:622:7]
  ; ASSIGN Child :=
  ; apply First_Child (function)
  %t17 = load i32, ptr %object_s12035, !range !7
  %t18 = call i32 @sparrow__json__first_child_s3434965801(ptr %this_s12034, i32 %t17)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t18, ptr %child_s12037  ; assignment
  ; [sparrow-json.adb:623:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L791
  ; -- loop header (L791)
L791:
  %ss.mark.entry.22 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.22, ptr %ss.mark.21
  ; -- WHILE condition
  ; apply Exists (function)
  %t24 = load i32, ptr %child_s12037, !range !7
  %t25 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12034, i32 %t24)
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L792, label %L793  ; WHILE cond -> body/exit
  ; -- loop body (L792)
L792:
  %ss.mark.entry.28 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.28, ptr %ss.mark.27
  ; [sparrow-json.adb:624:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text_Of (function)
  %t31 = getelementptr i8, ptr %this_s12034, i64 12  ; field
  %t32 = load {ptr, ptr}, ptr %t31  ; .Nodes
  %a.data = extractvalue {ptr, ptr} %t32, 0
  %a.bounds = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t39 = icmp eq ptr %a.data, null
  br i1 %t39, label %L795, label %L796, !prof !0
L795:
  br label %L797
L797:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; access check (null dereference)
  unreachable
L796:
  %t41 = load i32, ptr %child_s12037, !range !7
  %a.last = sext i32 %t41 to i64
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t43  ; index - first
  %t46 = sub i64 %t44, %t43
  %t47 = add i64 %t46, 1
  %t48 = icmp slt i64 %t47, 1
  %index.room = select i1 %t48, i64 0, i64 %t47  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L798, label %L799, !prof !0
L798:
  br label %L797  ; index check failed
L799:
  %t51 = sext i32 %t41 to i64
  %t52 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t51, %t52  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [25 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t55 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  %t56 = call {ptr, ptr} @sparrow__json__text_of_s2728905490(ptr %this_s12034, ptr %t55)
  ; apply Str (type conversion)
  %t57 = load {ptr, ptr}, ptr %name_s12036
  %a.bounds.58 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t65 = icmp sle i32 %a1.first.60, %a1.last.62
  %t66 = icmp slt i32 %a1.first.60, 1
  %t67 = icmp sgt i32 %a1.first.60, 2147483647
  %t68 = or i1 %t66, %t67  ; low bound outside index subtype
  %t69 = icmp slt i32 %a1.last.62, 1
  %t70 = icmp sgt i32 %a1.last.62, 2147483647
  %t71 = or i1 %t69, %t70  ; high bound outside index subtype
  %t72 = or i1 %t68, %t71
  %t73 = and i1 %t65, %t72  ; non-null dim bound outside index subtype
  br i1 %t73, label %L800, label %L801, !prof !0
L800:
  br label %L797  ; array bound outside target index subtype
L801:
  %a.bounds.74 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  %a1.first.76 = load i32, ptr %a1.first.addr.75
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %t79 = sext i32 %a1.first.76 to i64
  %t80 = sext i32 %a1.last.78 to i64
  %t81 = sub i64 %t80, %t79
  %t82 = add i64 %t81, 1
  %t83 = icmp sgt i64 %t79, %t80
  %t84 = select i1 %t83, i64 0, i64 %t82
  %a.bounds.85 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %t90 = sext i32 %a1.first.87 to i64
  %t91 = sext i32 %a1.last.89 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = icmp eq i64 %t84, %t95
  %a.data.97 = extractvalue {ptr, ptr} %t56, 0
  %a.data.98 = extractvalue {ptr, ptr} %t57, 0
  %t99 = icmp eq i64 %t84, 0
  %t100 = icmp eq i64 %t95, 0
  %t101 = and i1 %t99, %t100
  store i1 %t96, ptr %t102
  br i1 %t96, label %L802, label %L803
L802:
  %t103 = call i32 @memcmp (ptr %a.data.97, ptr %a.data.98, i64 %t84)
  %t104 = icmp eq i32 %t103, 0
  store i1 %t104, ptr %t102
  br label %L803
L803:
  %t105 = load i1, ptr %t102
  %t106 = or i1 %t101, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L804, label %L805  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L804:
  ; [sparrow-json.adb:625:13]
  ; RETURN from Member
  %t109 = load i32, ptr %child_s12037, !range !7
  ; bound check omitted: the operands confine the value to Node_Count
  %ss.mark.held.110 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.110)  ; leaving every secondary stack master
  ret i32 %t109
L805:
  br label %L794
  ; -- END IF
L794:
  ; [sparrow-json.adb:627:10]
  ; ASSIGN Child :=
  ; apply Next_Sibling (function)
  %t112 = load i32, ptr %child_s12037, !range !7
  %t113 = call i32 @sparrow__json__next_sibling_s3434965801(ptr %this_s12034, i32 %t112)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t113, ptr %child_s12037  ; assignment
  %ss.mark.held.115 = load { ptr, i64, i64 }, ptr %ss.mark.27
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.115)  ; secondary stack master left
  %ss.mark.held.116 = load { ptr, i64, i64 }, ptr %ss.mark.21
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.116)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L791
  ; -- END LOOP (L793)
L793:
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark.21
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; secondary stack master left
  ; [sparrow-json.adb:629:7]
  ; RETURN from Member
  ; bound check omitted: the operands confine the value to Node_Count
  %ss.mark.held.119 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.119)  ; leaving every secondary stack master
  ret i32 0
}


; ============================================================
; FUNCTION Element
  ; [sparrow-json.adb:636:4]
; ============================================================
define i32 @sparrow__json__element_s3866508850(ptr nonnull readonly nocapture %p0, i32 %p1, i32 %p2) {
entry:
  %list_s12039 = alloca i32
  %position_s12040 = alloca i32
  %child_s12041 = alloca i32
  %left_s12042 = alloca i32
  %this_s12038 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %list_s12039
  store i32 %p2, ptr %position_s12040
  ; [sparrow-json.adb:637:7]
  ; VAR Child : i32
  ; [sparrow-json.adb:638:7]
  ; VAR Left : i32
  %t5 = load i32, ptr %position_s12040, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %left_s12042
  ; [sparrow-json.adb:640:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind_Of (function)
  %t7 = load i32, ptr %list_s12039, !range !7
  %t8 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12038, i32 %t7)
  %t10 = icmp ne i8 %t8, 5
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L809, label %L810  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L809:
  ; [sparrow-json.adb:641:10]
  ; RETURN from Element
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 0
L810:
  br label %L808
  ; -- END IF
L808:
  ; [sparrow-json.adb:643:7]
  ; ASSIGN Child :=
  ; apply First_Child (function)
  %t15 = load i32, ptr %list_s12039, !range !7
  %t16 = call i32 @sparrow__json__first_child_s3434965801(ptr %this_s12038, i32 %t15)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t16, ptr %child_s12041  ; assignment
  ; [sparrow-json.adb:644:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L811
  ; -- loop header (L811)
L811:
  ; -- WHILE condition
  ; apply Exists (function)
  %t20 = load i32, ptr %child_s12041, !range !7
  %t21 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12038, i32 %t20)
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L812, label %L813  ; WHILE cond -> body/exit
  ; -- loop body (L812)
L812:
  ; [sparrow-json.adb:645:10]
  ; IF statement
  ; -- evaluate condition
  %t23 = load i32, ptr %left_s12042, !range !9
  %t24 = add i32 0, 0
  %t25 = icmp eq i32 %t23, %t24
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L815, label %L816  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L815:
  ; [sparrow-json.adb:646:13]
  ; RETURN from Element
  %t28 = load i32, ptr %child_s12041, !range !7
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 %t28
L816:
  br label %L814
  ; -- END IF
L814:
  ; [sparrow-json.adb:648:10]
  ; ASSIGN Left :=
  %t29 = load i32, ptr %left_s12042, !range !9
  %t30 = add i32 0, 1
  %t32 = sub nsw i32 %t29, %t30  ; wrapping here is erroneous or impossible
  %t36 = icmp sge i32 %t32, 0
  %t37 = icmp sle i32 %t32, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L818, label %L817, !prof !1
L817:
  br label %L819
L819:
  %t39 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t39)  ; bound check
  unreachable
L818:
  store i32 %t32, ptr %left_s12042  ; assignment
  ; [sparrow-json.adb:649:10]
  ; ASSIGN Child :=
  ; apply Next_Sibling (function)
  %t41 = load i32, ptr %child_s12041, !range !7
  %t42 = call i32 @sparrow__json__next_sibling_s3434965801(ptr %this_s12038, i32 %t41)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t42, ptr %child_s12041  ; assignment
  ; -- back to loop header
  br label %L811
  ; -- END LOOP (L813)
L813:
  ; [sparrow-json.adb:651:7]
  ; RETURN from Element
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 0
}


; ============================================================
; FUNCTION Step
  ; [sparrow-json.adb:659:4]
; ============================================================
define i32 @sparrow__json__step_s4135874505(ptr nonnull readonly nocapture %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %current_s12045 = alloca i32
  %name_s12046 = alloca {ptr, ptr}
  %position_s12047 = alloca i32
  %t54 = alloca i8
  %symbol__component_s12133 = alloca ptr  ; the component this iteration names
  %t55 = alloca i64  ; which component the iteration is at
  %symbol__component_s12050 = alloca ptr  ; the component this iteration names
  %t94 = alloca i64  ; which component the iteration is at
  %this_s12044 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %current_s12045
  store {ptr, ptr} %p2, ptr %name_s12046
  ; [sparrow-json.adb:660:7]
  ; VAR Position : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %position_s12047
  ; [sparrow-json.adb:662:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %name_s12046
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = sext i32 %a1.first to i64
  %t14 = sext i32 %a1.last to i64
  %t15 = sub i64 %t14, %t13
  %t16 = add i64 %t15, 1
  %t17 = icmp sgt i64 %t13, %t14
  %t18 = select i1 %t17, i64 0, i64 %t16
  %t19 = add i32 0, 0
  %t21 = sext i32 %t19 to i64
  %t20 = icmp eq i64 %t18, %t21
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L823, label %L824  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L823:
  ; [sparrow-json.adb:663:10]
  ; RETURN from Step
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 0
L824:
  br label %L822
  ; -- END IF
L822:
  ; [sparrow-json.adb:665:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind_Of (function)
  %t26 = load i32, ptr %current_s12045, !range !7
  %t27 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12044, i32 %t26)
  %t29 = icmp eq i8 %t27, 5
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Landthen_check828
Landthen_check828:
  br i1 %t31, label %Landthen_right826, label %Landthen_done827
Landthen_right826:
  %t33 = load {ptr, ptr}, ptr %name_s12046
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = sext i32 %a1.first.36 to i64
  %t40 = sext i32 %a1.last.38 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = add i32 0, 9
  %t47 = sext i32 %t45 to i64
  %t46 = icmp sle i64 %t44, %t47
  %t48 = zext i1 %t46 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge829
Landthen_merge829:
  br label %Landthen_done827
Landthen_done827:
  %t50 = phi i1 [ false, %Landthen_check828 ], [ %t49, %Landthen_merge829 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Landthen_check832
Landthen_check832:
  br i1 %t52, label %Landthen_right830, label %Landthen_done831
Landthen_right830:
  ; [sparrow-json.adb:667:19]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t54
  ; [sparrow-json.adb:667:19]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t56 = load {ptr, ptr}, ptr %name_s12046
  %a.data = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = sext i32 %a1.first.60 to i64
  %t64 = sext i32 %a1.last.62 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %Symbol.last = sub i64 %t68, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t68, 0
  br i1 %Symbol.none, label %L838, label %L835, !prof !5  ; -> loop.exit / loop.init
L835:
  store i64 0, ptr %t55
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L836
L836:
  %t73 = load i64, ptr %t55
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t73  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12133  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t76 = load ptr, ptr %symbol__component_s12133  ; renamed address
  %t75 = load i8, ptr %t76
  %t77 = add i8 0, 48
  %t78 = add i8 0, 57
  %t79 = zext i8 %t75 to i32
  %t80 = zext i8 %t77 to i32
  %t81 = zext i8 %t78 to i32
  %t82 = icmp sge i32 %t79, %t80
  %t83 = icmp sle i32 %t79, %t81
  %t84 = and i1 %t82, %t83
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L839, label %L840  ; the predicate decides / the domain goes on
L840:
  br label %L834
L839:
  br label %L837
L837:
  %t87 = icmp eq i64 %t73, %Symbol.last
  br i1 %t87, label %L838, label %L841  ; -> loop.exit / loop.inc
L841:
  %t88 = add nsw i64 %t73, 1
  store i64 %t88, ptr %t55
  br label %L836
L838:
  br label %L833
  ; -- the predicate decided the value before the domain ran out
L834:
  store i8 0, ptr %t54
  br label %L833
L833:
  %t89 = load i8, ptr %t54
  %t90 = icmp ne i8 %t89, 0
  br label %Landthen_merge842
Landthen_merge842:
  br label %Landthen_done831
Landthen_done831:
  %t91 = phi i1 [ false, %Landthen_check832 ], [ %t90, %Landthen_merge842 ]
  %t92 = zext i1 %t91 to i8
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L843, label %L844  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L843:
  ; [sparrow-json.adb:669:10]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t95 = load {ptr, ptr}, ptr %name_s12046
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = sext i32 %a1.first.99 to i64
  %t103 = sext i32 %a1.last.101 to i64
  %t104 = sub i64 %t103, %t102
  %t105 = add i64 %t104, 1
  %t106 = icmp sgt i64 %t102, %t103
  %t107 = select i1 %t106, i64 0, i64 %t105
  %Symbol.last.108 = sub i64 %t107, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none.110 = icmp sle i64 %t107, 0
  br i1 %Symbol.none.110, label %L848, label %L845, !prof !5  ; -> loop.exit / loop.init
L845:
  store i64 0, ptr %t94
  %iteration.mark.111 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L846
L846:
  %t112 = load i64, ptr %t94
  %a.elt.addr.113 = getelementptr inbounds i8, ptr %a.data.96, i64 %t112  ; &A (I)
  store ptr %a.elt.addr.113, ptr %symbol__component_s12050  ; the component this iteration names
  ; [sparrow-json.adb:670:13]
  ; ASSIGN Position :=
  %t114 = load i32, ptr %position_s12047, !range !9
  %t115 = add i32 0, 10
  %t117 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t114, i32 %t115)
  %t118 = extractvalue {i32, i1} %t117, 0
  %t119 = extractvalue {i32, i1} %t117, 1
  br i1 %t119, label %L849, label %L850, !prof !0
L849:
  br label %L851
L851:
  %t120 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t120)  ; arithmetic overflow
  unreachable
L850:
  %t123 = load ptr, ptr %symbol__component_s12050  ; renamed address
  %t122 = load i8, ptr %t123
  %t124 = zext i8 %t122 to i32
  %t126 = add i8 0, 48
  %t127 = zext i8 %t126 to i32
  %t129 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t124, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L852, label %L853, !prof !0
L852:
  br label %L851  ; arithmetic overflow
L853:
  %t133 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t118, i32 %t130)
  %t134 = extractvalue {i32, i1} %t133, 0
  %t135 = extractvalue {i32, i1} %t133, 1
  br i1 %t135, label %L854, label %L855, !prof !0
L854:
  br label %L851  ; arithmetic overflow
L855:
  %t139 = icmp sge i32 %t134, 0
  %t140 = icmp sle i32 %t134, 2147483647
  %t141 = and i1 %t139, %t140
  br i1 %t141, label %L857, label %L856, !prof !1
L856:
  br label %L851  ; bound check
L857:
  store i32 %t134, ptr %position_s12047  ; assignment
  ; [sparrow-json.adb:671:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t142 = load i32, ptr %position_s12047, !range !9
  %t143 = add i32 0, 10
  %t144 = add i32 0, 8
  %t146 = sext i32 %t143 to i64
  %t147 = sext i32 %t144 to i64
  %t148 = call i64 @__ada_integer_pow(i64 %t146, i64 %t147)
  %t149 = icmp slt i64 %t148, -2147483648
  %t150 = icmp sgt i64 %t148, 2147483647
  %t151 = or i1 %t149, %t150
  br i1 %t151, label %L858, label %L859, !prof !0
L858:
  br label %L851  ; exponentiation overflow
L859:
  %t152 = trunc i64 %t148 to i32
  %t153 = icmp sge i32 %t142, %t152
  %t154 = zext i1 %t153 to i8
  %t155 = icmp ne i8 %t154, 0
  br i1 %t155, label %L848, label %L860
L860:
  br label %L847
L847:
  %t156 = icmp eq i64 %t112, %Symbol.last.108
  br i1 %t156, label %L848, label %L861  ; -> loop.exit / loop.inc
L861:
  %t157 = add nsw i64 %t112, 1
  store i64 %t157, ptr %t94
  br label %L846
L848:
  ; [sparrow-json.adb:673:10]
  ; RETURN from Step
  ; apply Element (function)
  %t159 = load i32, ptr %current_s12045, !range !7
  %t160 = load i32, ptr %position_s12047, !range !9
  %t161 = call i32 @sparrow__json__element_s3866508850(ptr %this_s12044, i32 %t159, i32 %t160)
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 %t161
L844:
  br label %L825
  ; -- END IF
L825:
  ; [sparrow-json.adb:675:7]
  ; RETURN from Step
  ; apply Member (function)
  %t163 = load i32, ptr %current_s12045, !range !7
  %t164 = load {ptr, ptr}, ptr %name_s12046
  %t165 = call i32 @sparrow__json__member_s4135874505(ptr %this_s12044, i32 %t163, {ptr, ptr} %t164)
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 %t165
}


; ============================================================
; FUNCTION Find
  ; [sparrow-json.adb:678:4]
; ============================================================
define i32 @sparrow__json__find_s2785186249(ptr nonnull readonly nocapture %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %path_s12053 = alloca {ptr, ptr}
  %from_s12054 = alloca i32
  %current_s12055 = alloca i32
  %start_s12056 = alloca i32
  %index_s12057 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12052 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s12053
  store i32 %p2, ptr %from_s12054
  ; [sparrow-json.adb:679:7]
  ; VAR Current : i32
  ; [sparrow-json.adb:679:32]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Exists (function)
  %t6 = load i32, ptr %from_s12054, !range !7
  %t7 = call i8 @sparrow__json__exists_s3676453575(ptr %this_s12052, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L865, label %L866  ; IF expression condition
L865:
  %t9 = load i32, ptr %from_s12054, !range !7
  br label %L867
L867:
  br label %L864
L866:
  br label %L868
L868:
  br label %L864
L864:
  %t11 = phi i32 [ %t9, %L867 ], [ 0, %L868 ]
  store i32 %t11, ptr %current_s12055
  ; [sparrow-json.adb:680:7]
  ; VAR Start : i32
  ; [sparrow-json.adb:682:7]
  ; IF statement
  ; -- evaluate condition
  %t13 = load {ptr, ptr}, ptr %path_s12053
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = add i32 0, 0
  %t27 = sext i32 %t25 to i64
  %t26 = icmp eq i64 %t24, %t27
  %t28 = zext i1 %t26 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_check872
Lorelse_check872:
  br i1 %t29, label %Lorelse_done871, label %Lorelse_right870
Lorelse_right870:
  %t30 = load i32, ptr %current_s12055, !range !7
  %t32 = icmp eq i32 %t30, 0
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br label %Lorelse_merge873
Lorelse_merge873:
  br label %Lorelse_done871
Lorelse_done871:
  %t35 = phi i1 [ true, %Lorelse_check872 ], [ %t34, %Lorelse_merge873 ]
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br i1 %t37, label %L874, label %L875  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L874:
  ; [sparrow-json.adb:683:10]
  ; RETURN from Find
  %t38 = load i32, ptr %current_s12055, !range !7
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 %t38

  ; -- ELSIF #1
  ; [sparrow-json.adb:684:7]
L875:
  ; apply Path (symbol)
  %t39 = load {ptr, ptr}, ptr %path_s12053
  %a.data = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t47 = load {ptr, ptr}, ptr %path_s12053
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %a.last = sext i32 %a1.last.50 to i64
  %t52 = sext i32 %a1.first.43 to i64
  %t53 = sext i32 %a1.last.45 to i64
  %index.offset = sub i64 %a.last, %t52  ; index - first
  %t55 = sub i64 %t53, %t52
  %t56 = add i64 %t55, 1
  %t57 = icmp slt i64 %t56, 1
  %index.room = select i1 %t57, i64 0, i64 %t56  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L876, label %L877, !prof !0
L876:
  br label %L878
L878:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t60)  ; index check failed
  unreachable
L877:
  %t61 = sext i32 %a1.last.50 to i64
  %t62 = sext i32 %a1.first.43 to i64
  %elt.offset = sub nsw i64 %t61, %t62  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t66 = add i8 0, 46
  %t67 = icmp eq i8 %a.elt, %t66
  %t68 = zext i1 %t67 to i8
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L879, label %L880  ; ELSIF cond
L879:
  ; [sparrow-json.adb:685:10]
  ; RETURN from Find
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 0
L880:
  br label %L869
  ; -- END IF
L869:
  ; [sparrow-json.adb:687:7]
  ; ASSIGN Start :=
  %t72 = load {ptr, ptr}, ptr %path_s12053
  %a.bounds.73 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  store i32 %a1.first.75, ptr %start_s12056  ; assignment
  ; [sparrow-json.adb:688:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t77 = load {ptr, ptr}, ptr %path_s12053
  %a.bounds.78 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.80, %a1.last.82
  br i1 %Index.range.null, label %L884, label %L881, !prof !5  ; -> loop.exit / loop.init
L881:
  store i32 %a1.first.80, ptr %index_s12057
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L882
L882:
  %t85 = load i32, ptr %index_s12057
  ; [sparrow-json.adb:689:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Path (symbol)
  %t86 = load {ptr, ptr}, ptr %path_s12053
  %a.data.87 = extractvalue {ptr, ptr} %t86, 0
  %a.bounds.88 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = load i32, ptr %index_s12057, !range !10
  %t94 = sext i32 %t93 to i64
  %t95 = sext i32 %a1.first.90 to i64
  %elt.offset.96 = sub nsw i64 %t94, %t95  ; index - A'FIRST
  %a.elt.addr.97 = getelementptr inbounds i8, ptr %a.data.87, i64 %elt.offset.96  ; &A (I)
  %a.elt.98 = load i8, ptr %a.elt.addr.97  ; A (I)
  %t99 = add i8 0, 46
  %t100 = icmp eq i8 %a.elt.98, %t99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Lorelse_check888
Lorelse_check888:
  br i1 %t102, label %Lorelse_done887, label %Lorelse_right886
Lorelse_right886:
  %t103 = load i32, ptr %index_s12057, !range !10
  %t105 = load {ptr, ptr}, ptr %path_s12053
  %a.bounds.106 = extractvalue {ptr, ptr} %t105, 1
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.106, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %t109 = icmp eq i32 %t103, %a1.last.108
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br label %Lorelse_merge889
Lorelse_merge889:
  br label %Lorelse_done887
Lorelse_done887:
  %t112 = phi i1 [ true, %Lorelse_check888 ], [ %t111, %Lorelse_merge889 ]
  %t113 = zext i1 %t112 to i8
  %t114 = icmp ne i8 %t113, 0
  br i1 %t114, label %L890, label %L891  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L890:
  ; [sparrow-json.adb:690:13]
  ; ASSIGN Current :=
  ; apply Step (function)
  %t116 = load i32, ptr %current_s12055, !range !7
  ; apply Path (symbol)
  %t117 = load {ptr, ptr}, ptr %path_s12053
  %a.data.118 = extractvalue {ptr, ptr} %t117, 0
  %a.bounds.119 = extractvalue {ptr, ptr} %t117, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %t124 = load i32, ptr %start_s12056, !range !10
  ; [sparrow-json.adb:690:61]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Path (symbol)
  %t125 = load {ptr, ptr}, ptr %path_s12053
  %a.data.126 = extractvalue {ptr, ptr} %t125, 0
  %a.bounds.127 = extractvalue {ptr, ptr} %t125, 1
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 0
  %a1.first.129 = load i32, ptr %a1.first.addr.128
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.131 = load i32, ptr %a1.last.addr.130
  %t132 = load i32, ptr %index_s12057, !range !10
  %t133 = sext i32 %t132 to i64
  %t134 = sext i32 %a1.first.129 to i64
  %elt.offset.135 = sub nsw i64 %t133, %t134  ; index - A'FIRST
  %a.elt.addr.136 = getelementptr inbounds i8, ptr %a.data.126, i64 %elt.offset.135  ; &A (I)
  %a.elt.137 = load i8, ptr %a.elt.addr.136  ; A (I)
  %t138 = add i8 0, 46
  %t139 = icmp eq i8 %a.elt.137, %t138
  %t140 = zext i1 %t139 to i8
  %t141 = icmp ne i8 %t140, 0
  br i1 %t141, label %L893, label %L894  ; IF expression condition
L893:
  %t142 = load i32, ptr %index_s12057, !range !10
  %t143 = add i32 0, 1
  %t145 = sub nsw i32 %t142, %t143  ; wrapping here is erroneous or impossible
  br label %L895
L895:
  br label %L892
L894:
  %t146 = load i32, ptr %index_s12057, !range !10
  br label %L896
L896:
  br label %L892
L892:
  %t147 = phi i32 [ %t145, %L895 ], [ %t146, %L896 ]
  %t148 = icmp slt i32 %t124, %a1.first.121
  %t149 = icmp sgt i32 %t124, %a1.last.123
  %t150 = or i1 %t148, %t149
  %t151 = icmp slt i32 %t147, %a1.first.121
  %t152 = or i1 %t150, %t151
  %t153 = icmp sgt i32 %t147, %a1.last.123
  %t154 = or i1 %t152, %t153
  %t155 = icmp sle i32 %t124, %t147
  %t156 = and i1 %t154, %t155
  br i1 %t156, label %L897, label %L898, !prof !0
L897:
  br label %L878  ; slice bound outside array
L898:
  %t157 = sub i32 %t124, %a1.first.121
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.118, i32 %t157  ; &A (slice'FIRST)
  %a1.first.addr.160 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t124, ptr %a1.first.addr.160
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t147, ptr %a1.last.addr.161
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t164 = call i32 @sparrow__json__step_s4135874505(ptr %this_s12052, i32 %t116, {ptr, ptr} %fat)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t164, ptr %current_s12055  ; assignment
  ; [sparrow-json.adb:691:13]
  ; IF statement
  ; -- evaluate condition
  %t166 = load i32, ptr %current_s12055, !range !7
  %t168 = icmp eq i32 %t166, 0
  %t169 = zext i1 %t168 to i8
  %t170 = icmp ne i8 %t169, 0
  br i1 %t170, label %L900, label %L901  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L900:
  ; [sparrow-json.adb:692:16]
  ; RETURN from Find
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 0
L901:
  br label %L899
  ; -- END IF
L899:
  ; [sparrow-json.adb:694:13]
  ; IF statement
  ; -- evaluate condition
  %t172 = load i32, ptr %index_s12057, !range !10
  %t174 = load {ptr, ptr}, ptr %path_s12053
  %a.bounds.175 = extractvalue {ptr, ptr} %t174, 1
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.175, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %t178 = icmp slt i32 %t172, %a1.last.177
  %t179 = zext i1 %t178 to i8
  %t180 = icmp ne i8 %t179, 0
  br i1 %t180, label %L903, label %L904  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L903:
  ; [sparrow-json.adb:695:16]
  ; ASSIGN Start :=
  %t181 = load i32, ptr %index_s12057, !range !10
  %t182 = add i32 0, 1
  %t184 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t181, i32 %t182)
  %t185 = extractvalue {i32, i1} %t184, 0
  %t186 = extractvalue {i32, i1} %t184, 1
  br i1 %t186, label %L905, label %L906, !prof !0
L905:
  br label %L878  ; arithmetic overflow
L906:
  %t190 = icmp sge i32 %t185, 1
  %t191 = icmp sle i32 %t185, 2147483647
  %t192 = and i1 %t190, %t191
  br i1 %t192, label %L908, label %L907, !prof !1
L907:
  br label %L878  ; bound check
L908:
  store i32 %t185, ptr %start_s12056  ; assignment
  br label %L902
L904:
  br label %L902
  ; -- END IF
L902:
  br label %L885
L891:
  br label %L885
  ; -- END IF
L885:
  br label %L883
L883:
  %Index.at.last = icmp eq i32 %t85, %a1.last.82
  br i1 %Index.at.last, label %L884, label %L909  ; -> loop.exit / loop.inc
L909:
  %t194 = add nsw i32 %t85, 1
  store i32 %t194, ptr %index_s12057
  br label %L882
L884:
  ; [sparrow-json.adb:699:7]
  ; RETURN from Find
  %t195 = load i32, ptr %current_s12055, !range !7
  ; bound check omitted: the operands confine the value to Node_Count
  ret i32 %t195
}


; ============================================================
; FUNCTION Text
  ; [sparrow-json.adb:706:4]
; ============================================================
define {ptr, ptr} @sparrow__json__text_s4063376488(ptr nonnull readonly nocapture %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3) {
entry:
  %path_s12059 = alloca {ptr, ptr}
  %default_s12060 = alloca {ptr, ptr}
  %from_s12061 = alloca i32
  %item_s12062 = alloca i32
  %this_s12058 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s12059
  store {ptr, ptr} %p2, ptr %default_s12060
  store i32 %p3, ptr %from_s12061
  ; [sparrow-json.adb:710:7]
  ; CONST Item : i32
  ; apply Find (function)
  %t6 = load {ptr, ptr}, ptr %path_s12059
  %t7 = load i32, ptr %from_s12061, !range !7
  %t8 = call i32 @sparrow__json__find_s2785186249(ptr %this_s12058, {ptr, ptr} %t6, i32 %t7)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t8, ptr %item_s12062
  ; [sparrow-json.adb:712:7]
  ; RETURN from Text
  ; [sparrow-json.adb:712:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Kind_Of (function)
  %t10 = load i32, ptr %item_s12062, !range !7
  %t11 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12058, i32 %t10)
  %t13 = icmp eq i8 %t11, 4
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L913, label %L914  ; IF expression condition
L913:
  ; apply Value (function)
  %t17 = load i32, ptr %item_s12062, !range !7
  %t18 = call {ptr, ptr} @sparrow__json__value_s3969430348(ptr %this_s12058, i32 %t17)
  br label %L915
L915:
  br label %L912
L914:
  %t19 = load {ptr, ptr}, ptr %default_s12060
  br label %L916
L916:
  br label %L912
L912:
  %t20 = phi {ptr, ptr} [ %t18, %L915 ], [ %t19, %L916 ]
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = mul i64 %t32, 1
  %a.block.bytes = add i64 %t33, 8  ; bounds and elements together
  %a.bounds.35 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.36 = getelementptr i8, ptr %a.bounds.35, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.35, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.36, ptr %a.data, i64 %t33, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.36, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.35, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-json.adb:715:4]
; ============================================================
define i64 @sparrow__json__integer_value_s3733771962(ptr nonnull readonly nocapture %p0, {ptr, ptr} %p1, i64 %p2, i32 %p3) {
entry:
  %path_s12064 = alloca {ptr, ptr}
  %default_s12065 = alloca i64
  %from_s12066 = alloca i32
  %result_s12067 = alloca i64
  %valid_s12068 = alloca i8, align 4
  %t11 = alloca i64  ; copy-in/copy-out temp
  %t14 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L918, label %L917, !prof !1  ; stack extent probe
L917:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L918
L918:
  %this_s12063 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s12064
  store i64 %p2, ptr %default_s12065
  store i32 %p3, ptr %from_s12066
  ; [sparrow-json.adb:719:7]
  ; VAR Result : i64
  ; [sparrow-json.adb:720:7]
  ; VAR Valid : i8
  ; [sparrow-json.adb:722:7]
  ; CALL Get_Integer
  ; apply Get_Integer (procedure)
  ; apply Find (function)
  %t7 = load {ptr, ptr}, ptr %path_s12064
  %t8 = load i32, ptr %from_s12066, !range !7
  %t9 = call i32 @sparrow__json__find_s2785186249(ptr %this_s12063, {ptr, ptr} %t7, i32 %t8)
  %t12 = load i64, ptr %result_s12067
  store i64 %t12, ptr %t11  ; copy-in
  %t15 = load i8, ptr %valid_s12068
  store i8 %t15, ptr %t14  ; copy-in
  call void @sparrow__json__get_integer_s2198352556(ptr %this_s12063, i32 %t9, ptr %t11, ptr %t14)
  %t16 = load i64, ptr %t11  ; copy-out
  store i64 %t16, ptr %result_s12067  ; OUT param copy-back
  %t17 = load i8, ptr %t14  ; copy-out
  %t20 = sext i8 %t17 to i32
  %t21 = icmp sge i32 %t20, 0
  %t22 = icmp sle i32 %t20, 1
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L920, label %L919, !prof !1
L919:
  br label %L921
L921:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L920:
  store i8 %t17, ptr %valid_s12068  ; OUT param copy-back
  ; [sparrow-json.adb:723:7]
  ; RETURN from Integer_Value
  ; [sparrow-json.adb:723:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t25 = load i8, ptr %valid_s12068
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L923, label %L924  ; IF expression condition
L923:
  %t27 = load i64, ptr %result_s12067
  br label %L925
L925:
  br label %L922
L924:
  %t28 = load i64, ptr %default_s12065
  br label %L926
L926:
  br label %L922
L922:
  %t29 = phi i64 [ %t27, %L925 ], [ %t28, %L926 ]
  ret i64 %t29
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-json.adb:727:4]
; ============================================================
define double @sparrow__json__float_value_s3842019328(ptr nonnull readonly nocapture %p0, {ptr, ptr} %p1, double %p2, i32 %p3) {
entry:
  %path_s12070 = alloca {ptr, ptr}
  %default_s12071 = alloca double
  %from_s12072 = alloca i32
  %result_s12073 = alloca double
  %valid_s12074 = alloca i8, align 4
  %t11 = alloca double  ; copy-in/copy-out temp
  %t14 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L928, label %L927, !prof !1  ; stack extent probe
L927:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L928
L928:
  %this_s12069 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s12070
  store double %p2, ptr %default_s12071
  store i32 %p3, ptr %from_s12072
  ; [sparrow-json.adb:731:7]
  ; VAR Result : double
  ; [sparrow-json.adb:732:7]
  ; VAR Valid : i8
  ; [sparrow-json.adb:734:7]
  ; CALL Get_Float
  ; apply Get_Float (procedure)
  ; apply Find (function)
  %t7 = load {ptr, ptr}, ptr %path_s12070
  %t8 = load i32, ptr %from_s12072, !range !7
  %t9 = call i32 @sparrow__json__find_s2785186249(ptr %this_s12069, {ptr, ptr} %t7, i32 %t8)
  %t12 = load double, ptr %result_s12073
  store double %t12, ptr %t11  ; copy-in
  %t15 = load i8, ptr %valid_s12074
  store i8 %t15, ptr %t14  ; copy-in
  call void @sparrow__json__get_float_s3279158819(ptr %this_s12069, i32 %t9, ptr %t11, ptr %t14)
  %t16 = load double, ptr %t11  ; copy-out
  store double %t16, ptr %result_s12073  ; OUT param copy-back
  %t17 = load i8, ptr %t14  ; copy-out
  %t20 = sext i8 %t17 to i32
  %t21 = icmp sge i32 %t20, 0
  %t22 = icmp sle i32 %t20, 1
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L930, label %L929, !prof !1
L929:
  br label %L931
L931:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L930:
  store i8 %t17, ptr %valid_s12074  ; OUT param copy-back
  ; [sparrow-json.adb:735:7]
  ; RETURN from Float_Value
  ; [sparrow-json.adb:735:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t25 = load i8, ptr %valid_s12074
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L933, label %L934  ; IF expression condition
L933:
  %t27 = load double, ptr %result_s12073
  br label %L935
L935:
  br label %L932
L934:
  %t28 = load double, ptr %default_s12071
  br label %L936
L936:
  br label %L932
L932:
  %t29 = phi double [ %t27, %L935 ], [ %t28, %L936 ]
  ret double %t29
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-json.adb:738:4]
; ============================================================
define i8 @sparrow__json__boolean_value_s3642084594(ptr nonnull readonly nocapture %p0, {ptr, ptr} %p1, i8 %p2, i32 %p3) {
entry:
  %path_s12076 = alloca {ptr, ptr}
  %default_s12077 = alloca i8
  %from_s12078 = alloca i32
  %item_s12079 = alloca i32
  %this_s12075 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s12076
  store i8 %p2, ptr %default_s12077
  store i32 %p3, ptr %from_s12078
  ; [sparrow-json.adb:741:7]
  ; CONST Item : i32
  ; apply Find (function)
  %t6 = load {ptr, ptr}, ptr %path_s12076
  %t7 = load i32, ptr %from_s12078, !range !7
  %t8 = call i32 @sparrow__json__find_s2785186249(ptr %this_s12075, {ptr, ptr} %t6, i32 %t7)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t8, ptr %item_s12079
  ; [sparrow-json.adb:743:7]
  ; RETURN from Boolean_Value
  ; [sparrow-json.adb:743:15]
  ; CASE expression
  ; -- evaluate selecting expression
  ; apply Kind_Of (function)
  %t10 = load i32, ptr %item_s12079, !range !7
  %t11 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12075, i32 %t10)
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t11, label %L942 [ i8 1, label %L940 i8 2, label %L941 ]
  ; -- CASE expression alternatives
L940:
  br label %L943
L943:
  br label %L939
L941:
  br label %L944
L944:
  br label %L939
L942:
  %t14 = load i8, ptr %default_s12077, !range !8
  br label %L945
L945:
  br label %L939
L939:
  %t15 = phi i8 [ 1, %L943 ], [ 0, %L944 ], [ %t14, %L945 ]
  ret i8 %t15
}


; ============================================================
; FUNCTION Length
  ; [sparrow-json.adb:749:4]
; ============================================================
define i32 @sparrow__json__length_s2492444813(ptr nonnull readonly nocapture %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %path_s12081 = alloca {ptr, ptr}
  %from_s12082 = alloca i32
  %item_s12083 = alloca i32
  %t12 = alloca i1  ; membership choices
  %this_s12080 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s12081
  store i32 %p2, ptr %from_s12082
  ; [sparrow-json.adb:750:7]
  ; CONST Item : i32
  ; apply Find (function)
  %t6 = load {ptr, ptr}, ptr %path_s12081
  %t7 = load i32, ptr %from_s12082, !range !7
  %t8 = call i32 @sparrow__json__find_s2785186249(ptr %this_s12080, {ptr, ptr} %t6, i32 %t7)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t8, ptr %item_s12083
  ; [sparrow-json.adb:752:7]
  ; RETURN from Length
  ; [sparrow-json.adb:752:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Kind_Of (function)
  %t10 = load i32, ptr %item_s12083, !range !7
  %t11 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12080, i32 %t10)
  store i1 true, ptr %t12
  %t14 = icmp eq i8 %t11, 5
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t12
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t12
  %t18 = load i1, ptr %t12
  br i1 %t18, label %L950, label %L949  ; try the next choice while none has matched
L950:
  %t20 = icmp eq i8 %t11, 6
  %t21 = xor i1 %t20, 1
  %t22 = load i1, ptr %t12
  %t23 = and i1 %t22, %t21
  store i1 %t23, ptr %t12
  br label %L949
L949:
  %t24 = load i1, ptr %t12
  %t25 = xor i1 %t24, 1
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L951, label %L952  ; IF expression condition
L951:
  ; apply Child_Count (function)
  %t29 = load i32, ptr %item_s12083, !range !7
  %t30 = call i32 @sparrow__json__child_count_s2242993069(ptr %this_s12080, i32 %t29)
  br label %L953
L953:
  br label %L948
L952:
  %t31 = add i32 0, 0
  br label %L954
L954:
  br label %L948
L948:
  %t32 = phi i32 [ %t30, %L953 ], [ %t31, %L954 ]
  ret i32 %t32
}


; ============================================================
; FUNCTION Make_Rule
  ; [sparrow-json.adb:759:4]
; ============================================================
define ptr @sparrow__json__make_rule_s3764636875({ptr, ptr} %p0, i8 %p1, i8 %p2, i32 %p3, i32 %p4, i64 %p5, i64 %p6) {
entry:
  %path_s12085 = alloca {ptr, ptr}
  %needed_s12086 = alloca i8
  %of_shape_s12087 = alloca i8
  %shortest_s12088 = alloca i32
  %longest_s12089 = alloca i32
  %least_s12090 = alloca i64
  %most_s12091 = alloca i64
  %result_s12092 = alloca [94 x i8], align 8  ; record type
  store {ptr, ptr} %p0, ptr %path_s12085
  store i8 %p1, ptr %needed_s12086
  store i8 %p2, ptr %of_shape_s12087
  store i32 %p3, ptr %shortest_s12088
  store i32 %p4, ptr %longest_s12089
  store i64 %p5, ptr %least_s12090
  store i64 %p6, ptr %most_s12091
  ; [sparrow-json.adb:767:7]
  ; VAR Result : ptr
  %t6 = getelementptr i8, ptr %result_s12092, i64 68  ; field
  %t7 = load i8, ptr %needed_s12086, !range !8
  store i8 %t7, ptr %t6
  %t8 = getelementptr i8, ptr %result_s12092, i64 69  ; field
  %t9 = load i8, ptr %of_shape_s12087, !range !11
  store i8 %t9, ptr %t8
  %t10 = getelementptr i8, ptr %result_s12092, i64 70  ; field
  %t11 = load i32, ptr %shortest_s12088, !range !9
  store i32 %t11, ptr %t10
  %t12 = getelementptr i8, ptr %result_s12092, i64 74  ; field
  %t13 = load i32, ptr %longest_s12089, !range !9
  store i32 %t13, ptr %t12
  %t14 = getelementptr i8, ptr %result_s12092, i64 78  ; field
  %t15 = load i64, ptr %least_s12090
  store i64 %t15, ptr %t14
  %t16 = getelementptr i8, ptr %result_s12092, i64 86  ; field
  %t17 = load i64, ptr %most_s12091
  store i64 %t17, ptr %t16
  %t18 = getelementptr i8, ptr %result_s12092, i64 64  ; field
  %t20 = load {ptr, ptr}, ptr %path_s12085
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = trunc i64 %t31 to i32
  %t35 = icmp sge i32 %t32, 0
  %t36 = icmp sle i32 %t32, 64
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L958, label %L957, !prof !1
L957:
  br label %L959
L959:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; bound check
  unreachable
L958:
  store i32 %t32, ptr %t18
  %t39 = getelementptr i8, ptr %result_s12092, i64 0  ; field
  call void @llvm.memset.p0.i64(ptr %t39, i8 32, i64 64, i1 false)  ; aggregate components 0 .. 63
  ; [sparrow-json.adb:770:7]
  ; ASSIGN indexed/slice :=
  %t45 = getelementptr i8, ptr %result_s12092, i64 0  ; field
  %t46 = add i32 0, 1
  %t48 = load {ptr, ptr}, ptr %path_s12085
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = sext i32 %a1.first.51 to i64
  %t55 = sext i32 %a1.last.53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = sext i32 %t46 to i64
  %t63 = icmp slt i64 %t60, 1
  %t64 = icmp sgt i64 %t60, 64
  %t65 = or i1 %t63, %t64
  %t66 = icmp slt i64 %t59, 1
  %t67 = or i1 %t65, %t66
  %t68 = icmp sgt i64 %t59, 64
  %t69 = or i1 %t67, %t68
  %t70 = icmp sle i64 %t60, %t59
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L960, label %L961, !prof !0
L960:
  br label %L959  ; slice bound outside array
L961:
  %t72 = sub i64 %t60, 1  ; slice start - array low
  %t73 = sext i64 %t60 to i128
  %t74 = sext i64 %t59 to i128
  %t75 = sub i128 %t74, %t73
  %t76 = add i128 %t75, 1
  %t77 = icmp sgt i128 %t73, %t74
  %t78 = select i1 %t77, i128 0, i128 %t76
  %t79 = trunc i128 %t78 to i64
  ; apply Str (type conversion)
  %t80 = load {ptr, ptr}, ptr %path_s12085
  %a.bounds.81 = extractvalue {ptr, ptr} %t80, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t88 = icmp sle i32 %a1.first.83, %a1.last.85
  %t89 = icmp slt i32 %a1.first.83, 1
  %t90 = icmp sgt i32 %a1.first.83, 2147483647
  %t91 = or i1 %t89, %t90  ; low bound outside index subtype
  %t92 = icmp slt i32 %a1.last.85, 1
  %t93 = icmp sgt i32 %a1.last.85, 2147483647
  %t94 = or i1 %t92, %t93  ; high bound outside index subtype
  %t95 = or i1 %t91, %t94
  %t96 = and i1 %t88, %t95  ; non-null dim bound outside index subtype
  br i1 %t96, label %L962, label %L963, !prof !0
L962:
  br label %L959  ; array bound outside target index subtype
L963:
  %a.data = extractvalue {ptr, ptr} %t80, 0
  %a.bounds.100 = extractvalue {ptr, ptr} %t80, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  %a1.last.104 = load i32, ptr %a1.last.addr.103
  %t105 = sext i32 %a1.first.102 to i64
  %t106 = sext i32 %a1.last.104 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = icmp ne i64 %t110, %t79
  br i1 %t111, label %L964, label %L965, !prof !0
L964:
  br label %L959  ; length check failed
L965:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %t45, i64 %t72  ; &A (component)
  %a.elt.addr.113 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.113, i64 %t79, i1 false)
  ; [sparrow-json.adb:771:7]
  ; RETURN from Make_Rule
  %t114 = call ptr @__ada_sec_stack_alloc(i64 94)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t114, ptr %result_s12092, i64 94, i1 false)  ; record return copy
  ret ptr %t114
}


; ============================================================
; FUNCTION Required
  ; [sparrow-json.adb:774:4]
; ============================================================
define ptr @sparrow__json__required_s2395580118({ptr, ptr} %p0, i8 %p1, i32 %p2, i32 %p3, i64 %p4, i64 %p5) inlinehint {
entry:
  %path_s12093 = alloca {ptr, ptr}
  %of_shape_s12094 = alloca i8
  %shortest_s12095 = alloca i32
  %longest_s12096 = alloca i32
  %least_s12097 = alloca i64
  %most_s12098 = alloca i64
  store {ptr, ptr} %p0, ptr %path_s12093
  store i8 %p1, ptr %of_shape_s12094
  store i32 %p2, ptr %shortest_s12095
  store i32 %p3, ptr %longest_s12096
  store i64 %p4, ptr %least_s12097
  store i64 %p5, ptr %most_s12098
  ; [sparrow-json.adb:781:18]
  ; RETURN from Required
  %t5 = call ptr @__ada_sec_stack_alloc(i64 94)  ; the result, built where it is returned
  ; apply Make_Rule (function)
  %t6 = load {ptr, ptr}, ptr %path_s12093
  %t8 = load i8, ptr %of_shape_s12094, !range !11
  %t9 = load i32, ptr %shortest_s12095, !range !9
  %t10 = load i32, ptr %longest_s12096, !range !9
  %t11 = load i64, ptr %least_s12097
  %t12 = load i64, ptr %most_s12098
  %t13 = call ptr @sparrow__json__make_rule_s3764636875({ptr, ptr} %t6, i8 1, i8 %t8, i32 %t9, i32 %t10, i64 %t11, i64 %t12)
  call void @llvm.memcpy.p0.p0.i64(ptr %t5, ptr %t13, i64 94, i1 false)  ; record return copy
  ret ptr %t5
}


; ============================================================
; FUNCTION Optional
  ; [sparrow-json.adb:783:4]
; ============================================================
define ptr @sparrow__json__optional_s2395580118({ptr, ptr} %p0, i8 %p1, i32 %p2, i32 %p3, i64 %p4, i64 %p5) inlinehint {
entry:
  %path_s12099 = alloca {ptr, ptr}
  %of_shape_s12100 = alloca i8
  %shortest_s12101 = alloca i32
  %longest_s12102 = alloca i32
  %least_s12103 = alloca i64
  %most_s12104 = alloca i64
  store {ptr, ptr} %p0, ptr %path_s12099
  store i8 %p1, ptr %of_shape_s12100
  store i32 %p2, ptr %shortest_s12101
  store i32 %p3, ptr %longest_s12102
  store i64 %p4, ptr %least_s12103
  store i64 %p5, ptr %most_s12104
  ; [sparrow-json.adb:790:18]
  ; RETURN from Optional
  %t5 = call ptr @__ada_sec_stack_alloc(i64 94)  ; the result, built where it is returned
  ; apply Make_Rule (function)
  %t6 = load {ptr, ptr}, ptr %path_s12099
  %t8 = load i8, ptr %of_shape_s12100, !range !11
  %t9 = load i32, ptr %shortest_s12101, !range !9
  %t10 = load i32, ptr %longest_s12102, !range !9
  %t11 = load i64, ptr %least_s12103
  %t12 = load i64, ptr %most_s12104
  %t13 = call ptr @sparrow__json__make_rule_s3764636875({ptr, ptr} %t6, i8 0, i8 %t8, i32 %t9, i32 %t10, i64 %t11, i64 %t12)
  call void @llvm.memcpy.p0.p0.i64(ptr %t5, ptr %t13, i64 94, i1 false)  ; record return copy
  ret ptr %t5
}


; ============================================================
; FUNCTION Shape_Name
  ; [sparrow-json.adb:792:4]
; ============================================================
define {ptr, ptr} @sparrow__json__shape_name_s2789376225(i8 %p0) inlinehint {
entry:
  %of_shape_s12106 = alloca i8
  store i8 %p0, ptr %of_shape_s12106
  ; [sparrow-json.adb:793:7]
  ; RETURN from Shape_Name
  ; [sparrow-json.adb:793:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %of_shape_s12106, !range !11
  ; -- dispatch 7 alternative(s): 7 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L973 [ i8 0, label %L974 i8 1, label %L975 i8 2, label %L976 i8 3, label %L977 i8 4, label %L978 i8 5, label %L979 i8 6, label %L980 ]
  ; -- CASE expression alternatives
L974:
  %t6 = getelementptr [4 x i8], ptr @.str7, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  br label %L981
L981:
  br label %L972
L975:
  %t9 = getelementptr [8 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd8, 1
  br label %L982
L982:
  br label %L972
L976:
  %t12 = getelementptr [10 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd9, 1
  br label %L983
L983:
  br label %L972
L977:
  %t15 = getelementptr [13 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd10, 1
  br label %L984
L984:
  br label %L972
L978:
  %t18 = getelementptr [8 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.19 = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat.20 = insertvalue {ptr, ptr} %fat.data.19, ptr @.bnd11, 1
  br label %L985
L985:
  br label %L972
L979:
  %t21 = getelementptr [9 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.22 = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat.23 = insertvalue {ptr, ptr} %fat.data.22, ptr @.bnd12, 1
  br label %L986
L986:
  br label %L972
L980:
  %t24 = getelementptr [7 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr @.bnd13, 1
  br label %L987
L987:
  br label %L972
L973:
  br label %L988
L988:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; case expression: no alternative covers the selecting expression
  unreachable
L972:
  %t28 = phi {ptr, ptr} [ %fat, %L981 ], [ %fat.11, %L982 ], [ %fat.14, %L983 ], [ %fat.17, %L984 ], [ %fat.20, %L985 ], [ %fat.23, %L986 ], [ %fat.26, %L987 ]
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t35 = sext i32 %a1.first to i64
  %t36 = sext i32 %a1.last to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  %t41 = mul i64 %t40, 1
  %a.block.bytes = add i64 %t41, 8  ; bounds and elements together
  %a.bounds.43 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.44 = getelementptr i8, ptr %a.bounds.43, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.43, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.44, ptr %a.data, i64 %t41, i1 false)
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %a.data.44, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr %a.bounds.43, 1
  ret {ptr, ptr} %fat.46
}


; ============================================================
; FUNCTION Fits
  ; [sparrow-json.adb:802:4]
; ============================================================
define i8 @sparrow__json__fits_s2366767181(ptr nonnull readonly nocapture %p0, i32 %p1, i8 %p2) {
entry:
  %item_s12109 = alloca i32
  %of_shape_s12110 = alloca i8
  %number_s12111 = alloca i64
  %whole_s12112 = alloca i8, align 4
  %t21 = alloca i64  ; copy-in/copy-out temp
  %t24 = alloca i8  ; copy-in/copy-out temp
  %t39 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L990, label %L989, !prof !1  ; stack extent probe
L989:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L990
L990:
  %this_s12108 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %item_s12109
  store i8 %p2, ptr %of_shape_s12110
  ; [sparrow-json.adb:803:7]
  ; VAR Number : i64
  ; [sparrow-json.adb:804:7]
  ; VAR Whole : i8
  ; [sparrow-json.adb:806:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t5 = load i8, ptr %of_shape_s12110, !range !11
  ; -- dispatch 7 alternative(s): 7 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L991 [ i8 0, label %L992 i8 1, label %L993 i8 2, label %L994 i8 3, label %L995 i8 4, label %L996 i8 5, label %L997 i8 6, label %L998 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L992)
L992:
  ; [sparrow-json.adb:807:32]
  ; RETURN from Fits
  ; apply Kind_Of (function)
  %t7 = load i32, ptr %item_s12109, !range !7
  %t8 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12108, i32 %t7)
  %t10 = icmp eq i8 %t8, 4
  %t11 = zext i1 %t10 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t11
  ; -- alternative #2 body (L993)
L993:
  ; [sparrow-json.adb:808:32]
  ; RETURN from Fits
  ; apply Kind_Of (function)
  %t13 = load i32, ptr %item_s12109, !range !7
  %t14 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12108, i32 %t13)
  %t16 = icmp eq i8 %t14, 3
  %t17 = zext i1 %t16 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t17
  ; -- alternative #3 body (L994)
L994:
  ; [sparrow-json.adb:810:13]
  ; CALL Get_Integer
  ; apply Get_Integer (procedure)
  %t19 = load i32, ptr %item_s12109, !range !7
  %t22 = load i64, ptr %number_s12111
  store i64 %t22, ptr %t21  ; copy-in
  %t25 = load i8, ptr %whole_s12112
  store i8 %t25, ptr %t24  ; copy-in
  call void @sparrow__json__get_integer_s2198352556(ptr %this_s12108, i32 %t19, ptr %t21, ptr %t24)
  %t26 = load i64, ptr %t21  ; copy-out
  store i64 %t26, ptr %number_s12111  ; OUT param copy-back
  %t27 = load i8, ptr %t24  ; copy-out
  %t30 = sext i8 %t27 to i32
  %t31 = icmp sge i32 %t30, 0
  %t32 = icmp sle i32 %t30, 1
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L1000, label %L999, !prof !1
L999:
  br label %L1001
L1001:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; bound check
  unreachable
L1000:
  store i8 %t27, ptr %whole_s12112  ; OUT param copy-back
  ; [sparrow-json.adb:811:13]
  ; RETURN from Fits
  %t35 = load i8, ptr %whole_s12112
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t35
  ; -- alternative #4 body (L995)
L995:
  ; [sparrow-json.adb:812:32]
  ; RETURN from Fits
  ; apply Kind_Of (function)
  %t37 = load i32, ptr %item_s12109, !range !7
  %t38 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12108, i32 %t37)
  store i1 true, ptr %t39
  %t41 = icmp eq i8 %t38, 1
  %t42 = xor i1 %t41, 1
  %t43 = load i1, ptr %t39
  %t44 = and i1 %t43, %t42
  store i1 %t44, ptr %t39
  %t45 = load i1, ptr %t39
  br i1 %t45, label %L1003, label %L1002  ; try the next choice while none has matched
L1003:
  %t47 = icmp eq i8 %t38, 2
  %t48 = xor i1 %t47, 1
  %t49 = load i1, ptr %t39
  %t50 = and i1 %t49, %t48
  store i1 %t50, ptr %t39
  br label %L1002
L1002:
  %t51 = load i1, ptr %t39
  %t52 = xor i1 %t51, 1
  %t53 = zext i1 %t52 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t53
  ; -- alternative #5 body (L996)
L996:
  ; [sparrow-json.adb:813:32]
  ; RETURN from Fits
  ; apply Kind_Of (function)
  %t55 = load i32, ptr %item_s12109, !range !7
  %t56 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12108, i32 %t55)
  %t58 = icmp eq i8 %t56, 5
  %t59 = zext i1 %t58 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t59
  ; -- alternative #6 body (L997)
L997:
  ; [sparrow-json.adb:814:32]
  ; RETURN from Fits
  ; apply Kind_Of (function)
  %t61 = load i32, ptr %item_s12109, !range !7
  %t62 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12108, i32 %t61)
  %t64 = icmp eq i8 %t62, 6
  %t65 = zext i1 %t64 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t65
  ; -- alternative #7 body (L998)
L998:
  ; [sparrow-json.adb:815:32]
  ; RETURN from Fits
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
  ; -- END CASE (L991)
L991:
  br label %L1004
L1004:
  %t67 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t67)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Image
  ; [sparrow-json.adb:819:4]
; ============================================================
define {ptr, ptr} @sparrow__json__image_s4000210170(i32 %p0) inlinehint {
entry:
  %value_s12114 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1006, label %L1005, !prof !1  ; stack extent probe
L1005:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1006
L1006:
  store i32 %p0, ptr %value_s12114
  ; [sparrow-json.adb:820:38]
  ; RETURN from Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t5 = load i32, ptr %value_s12114, !range !9
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  %t7 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t6)
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = sext i32 %a1.first to i64
  %t15 = sext i32 %a1.last to i64
  %t16 = sub i64 %t15, %t14
  %t17 = add i64 %t16, 1
  %t18 = icmp sgt i64 %t14, %t15
  %t19 = select i1 %t18, i64 0, i64 %t17
  %t20 = mul i64 %t19, 1
  %a.block.bytes = add i64 %t20, 8  ; bounds and elements together
  %a.bounds.22 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.23 = getelementptr i8, ptr %a.bounds.22, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.22, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.23, ptr %a.data, i64 %t20, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.22, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Range_Problem
  ; [sparrow-json.adb:823:4]
; ============================================================
define {ptr, ptr} @sparrow__json__range_problem_s2930843696(ptr nonnull readonly nocapture dereferenceable(94) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1008, label %L1007, !prof !1  ; stack extent probe
L1007:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1008
L1008:
  %rule_of_s12116 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.adb:824:7]
  ; RETURN from Range_Problem
  ; [sparrow-json.adb:824:7]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %rule_of_s12116, i64 86  ; field
  %t7 = load i64, ptr %t6  ; .Most
  %t8 = add i64 0, 9223372036854775807  ; Last'LAST
  %t9 = icmp eq i64 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1010, label %L1011  ; IF expression condition
L1010:
  %t12 = getelementptr [17 x i8], ptr @.str14, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd14, 1
  ; apply Decimal_Image (function)
  %t16 = getelementptr i8, ptr %rule_of_s12116, i64 78  ; field
  %t17 = load i64, ptr %t16  ; .Least
  %t18 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t17)
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %a.data.30 = extractvalue {ptr, ptr} %t18, 0
  %t31 = sext i32 %a1.first to i64
  %t32 = sext i32 %a1.last to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = sext i32 %a1.first.27 to i64
  %t38 = sext i32 %a1.last.29 to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = add i64 %t36, %t42
  %t44 = icmp eq i64 %t36, 0
  %t45 = select i1 %t44, i32 %a1.first.27, i32 %a1.first  ; result low (null-left → right's low)
  %t46 = sext i32 %t45 to i64
  %t47 = add i64 %t46, %t43
  %t48 = sub i64 %t47, 1  ; low + total_len - 1
  %t49 = sext i32 %a1.last.29 to i64
  %t50 = select i1 %t44, i64 %t49, i64 %t48  ; result high (null-left → right's high)
  %t51 = icmp ne i64 %t43, 0
  %t53 = sext i32 2147483647 to i64
  %t54 = icmp sgt i64 %t50, %t53
  %t55 = and i1 %t54, %t51  ; upper-bound check (non-null result)
  br i1 %t55, label %L1012, label %L1013, !prof !0
L1012:
  br label %L1014
L1014:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t56)  ; catenation result upper bound exceeds index subtype
  unreachable
L1013:
  %a.block.bytes = add i64 %t43, 8  ; bounds and elements together
  %a.bounds.58 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.59 = getelementptr i8, ptr %a.bounds.58, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.59, ptr %a.data, i64 %t36, i1 false)
  %t60 = getelementptr i8, ptr %a.data.59, i64 %t36
  call void @llvm.memcpy.p0.p0.i64(ptr %t60, ptr %a.data.30, i64 %t42, i1 false)
  %t61 = trunc i64 %t50 to i32
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  store i32 %t45, ptr %a1.first.addr.62
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  store i32 %t61, ptr %a1.last.addr.63
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %a.data.59, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr %a.bounds.58, 1
  br label %L1015
L1015:
  br label %L1009
L1011:
  ; -- condition of arm #2
  %t67 = getelementptr i8, ptr %rule_of_s12116, i64 78  ; field
  %t68 = load i64, ptr %t67  ; .Least
  %t69 = add i64 0, -9223372036854775808  ; First'FIRST
  %t70 = icmp eq i64 %t68, %t69
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L1016, label %L1017  ; IF expression condition
L1016:
  %t73 = getelementptr [16 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %t73, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr @.bnd15, 1
  ; apply Decimal_Image (function)
  %t77 = getelementptr i8, ptr %rule_of_s12116, i64 86  ; field
  %t78 = load i64, ptr %t77  ; .Most
  %t79 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t78)
  %a.bounds.80 = extractvalue {ptr, ptr} %fat.75, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %a.data.85 = extractvalue {ptr, ptr} %fat.75, 0
  %a.bounds.86 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %a.data.91 = extractvalue {ptr, ptr} %t79, 0
  %t92 = sext i32 %a1.first.82 to i64
  %t93 = sext i32 %a1.last.84 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = sext i32 %a1.first.88 to i64
  %t99 = sext i32 %a1.last.90 to i64
  %t100 = sub i64 %t99, %t98
  %t101 = add i64 %t100, 1
  %t102 = icmp sgt i64 %t98, %t99
  %t103 = select i1 %t102, i64 0, i64 %t101
  %t104 = add i64 %t97, %t103
  %t105 = icmp eq i64 %t97, 0
  %t106 = select i1 %t105, i32 %a1.first.88, i32 %a1.first.82  ; result low (null-left → right's low)
  %t107 = sext i32 %t106 to i64
  %t108 = add i64 %t107, %t104
  %t109 = sub i64 %t108, 1  ; low + total_len - 1
  %t110 = sext i32 %a1.last.90 to i64
  %t111 = select i1 %t105, i64 %t110, i64 %t109  ; result high (null-left → right's high)
  %t112 = icmp ne i64 %t104, 0
  %t114 = sext i32 2147483647 to i64
  %t115 = icmp sgt i64 %t111, %t114
  %t116 = and i1 %t115, %t112  ; upper-bound check (non-null result)
  br i1 %t116, label %L1018, label %L1019, !prof !0
L1018:
  br label %L1014  ; catenation result upper bound exceeds index subtype
L1019:
  %a.block.bytes.117 = add i64 %t104, 8  ; bounds and elements together
  %a.bounds.118 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.117)
  %a.data.119 = getelementptr i8, ptr %a.bounds.118, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.119, ptr %a.data.85, i64 %t97, i1 false)
  %t120 = getelementptr i8, ptr %a.data.119, i64 %t97
  call void @llvm.memcpy.p0.p0.i64(ptr %t120, ptr %a.data.91, i64 %t103, i1 false)
  %t121 = trunc i64 %t111 to i32
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  store i32 %t106, ptr %a1.first.addr.122
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.118, i32 1
  store i32 %t121, ptr %a1.last.addr.123
  %fat.data.124 = insertvalue {ptr, ptr} undef, ptr %a.data.119, 0
  %fat.125 = insertvalue {ptr, ptr} %fat.data.124, ptr %a.bounds.118, 1
  br label %L1020
L1020:
  br label %L1009
L1017:
  %t126 = getelementptr [13 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd16, 1
  ; apply Decimal_Image (function)
  %t130 = getelementptr i8, ptr %rule_of_s12116, i64 78  ; field
  %t131 = load i64, ptr %t130  ; .Least
  %t132 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t131)
  %t133 = getelementptr [4 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.134 = insertvalue {ptr, ptr} undef, ptr %t133, 0
  %fat.135 = insertvalue {ptr, ptr} %fat.data.134, ptr @.bnd17, 1
  ; apply Decimal_Image (function)
  %t137 = getelementptr i8, ptr %rule_of_s12116, i64 86  ; field
  %t138 = load i64, ptr %t137  ; .Most
  %t139 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t138)
  %a.bounds.140 = extractvalue {ptr, ptr} %fat.128, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %a.data.145 = extractvalue {ptr, ptr} %fat.128, 0
  %a.bounds.146 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %a.data.151 = extractvalue {ptr, ptr} %t132, 0
  %a.bounds.152 = extractvalue {ptr, ptr} %fat.135, 1
  %a1.first.addr.153 = getelementptr inbounds i32, ptr %a.bounds.152, i32 0
  %a1.first.154 = load i32, ptr %a1.first.addr.153
  %a1.last.addr.155 = getelementptr inbounds i32, ptr %a.bounds.152, i32 1
  %a1.last.156 = load i32, ptr %a1.last.addr.155
  %a.data.157 = extractvalue {ptr, ptr} %fat.135, 0
  %a.bounds.158 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %a.data.163 = extractvalue {ptr, ptr} %t139, 0
  %t164 = sext i32 %a1.first.142 to i64
  %t165 = sext i32 %a1.last.144 to i64
  %t166 = sub i64 %t165, %t164
  %t167 = add i64 %t166, 1
  %t168 = icmp sgt i64 %t164, %t165
  %t169 = select i1 %t168, i64 0, i64 %t167
  %t170 = sext i32 %a1.first.148 to i64
  %t171 = sext i32 %a1.last.150 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %t176 = add i64 %t169, %t175
  %t177 = sext i32 %a1.first.154 to i64
  %t178 = sext i32 %a1.last.156 to i64
  %t179 = sub i64 %t178, %t177
  %t180 = add i64 %t179, 1
  %t181 = icmp sgt i64 %t177, %t178
  %t182 = select i1 %t181, i64 0, i64 %t180
  %t183 = add i64 %t176, %t182
  %t184 = sext i32 %a1.first.160 to i64
  %t185 = sext i32 %a1.last.162 to i64
  %t186 = sub i64 %t185, %t184
  %t187 = add i64 %t186, 1
  %t188 = icmp sgt i64 %t184, %t185
  %t189 = select i1 %t188, i64 0, i64 %t187
  %t190 = add i64 %t183, %t189
  %t191 = icmp eq i64 %t169, 0
  %t192 = select i1 %t191, i32 %a1.first.148, i32 %a1.first.142  ; result low (null-left → right's low)
  %t193 = icmp eq i64 %t176, 0
  %t194 = select i1 %t193, i32 %a1.first.154, i32 %t192  ; result low (null-left → right's low)
  %t195 = icmp eq i64 %t183, 0
  %t196 = select i1 %t195, i32 %a1.first.160, i32 %t194  ; result low (null-left → right's low)
  %t197 = sext i32 %t196 to i64
  %t198 = add i64 %t197, %t190
  %t199 = sub i64 %t198, 1  ; low + total_len - 1
  %t200 = sext i32 %a1.last.162 to i64
  %t201 = select i1 %t195, i64 %t200, i64 %t199  ; result high (null-left → right's high)
  %t202 = icmp ne i64 %t190, 0
  %t204 = sext i32 2147483647 to i64
  %t205 = icmp sgt i64 %t201, %t204
  %t206 = and i1 %t205, %t202  ; upper-bound check (non-null result)
  br i1 %t206, label %L1021, label %L1022, !prof !0
L1021:
  br label %L1014  ; catenation result upper bound exceeds index subtype
L1022:
  %a.block.bytes.207 = add i64 %t190, 8  ; bounds and elements together
  %a.bounds.208 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.207)
  %a.data.209 = getelementptr i8, ptr %a.bounds.208, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.209, ptr %a.data.145, i64 %t169, i1 false)
  %t210 = getelementptr i8, ptr %a.data.209, i64 %t169
  call void @llvm.memcpy.p0.p0.i64(ptr %t210, ptr %a.data.151, i64 %t175, i1 false)
  %t211 = add i64 %t169, %t175  ; past operand 2
  %t212 = getelementptr i8, ptr %a.data.209, i64 %t211
  call void @llvm.memcpy.p0.p0.i64(ptr %t212, ptr %a.data.157, i64 %t182, i1 false)
  %t213 = add i64 %t211, %t182  ; past operand 3
  %t214 = getelementptr i8, ptr %a.data.209, i64 %t213
  call void @llvm.memcpy.p0.p0.i64(ptr %t214, ptr %a.data.163, i64 %t189, i1 false)
  %t215 = trunc i64 %t201 to i32
  %a1.first.addr.216 = getelementptr inbounds i32, ptr %a.bounds.208, i32 0
  store i32 %t196, ptr %a1.first.addr.216
  %a1.last.addr.217 = getelementptr inbounds i32, ptr %a.bounds.208, i32 1
  store i32 %t215, ptr %a1.last.addr.217
  %fat.data.218 = insertvalue {ptr, ptr} undef, ptr %a.data.209, 0
  %fat.219 = insertvalue {ptr, ptr} %fat.data.218, ptr %a.bounds.208, 1
  br label %L1023
L1023:
  br label %L1009
L1009:
  %t220 = phi {ptr, ptr} [ %fat.65, %L1015 ], [ %fat.125, %L1020 ], [ %fat.219, %L1023 ]
  %a.data.221 = extractvalue {ptr, ptr} %t220, 0
  %a.bounds.222 = extractvalue {ptr, ptr} %t220, 1
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  %a1.first.224 = load i32, ptr %a1.first.addr.223
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.222, i32 1
  %a1.last.226 = load i32, ptr %a1.last.addr.225
  %t227 = sext i32 %a1.first.224 to i64
  %t228 = sext i32 %a1.last.226 to i64
  %t229 = sub i64 %t228, %t227
  %t230 = add i64 %t229, 1
  %t231 = icmp sgt i64 %t227, %t228
  %t232 = select i1 %t231, i64 0, i64 %t230
  %t233 = mul i64 %t232, 1
  %a.block.bytes.234 = add i64 %t233, 8  ; bounds and elements together
  %a.bounds.235 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.234)
  %a.data.236 = getelementptr i8, ptr %a.bounds.235, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.235, ptr %a.bounds.222, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.236, ptr %a.data.221, i64 %t233, i1 false)
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %a.data.236, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr %a.bounds.235, 1
  ret {ptr, ptr} %fat.238
}


; ============================================================
; FUNCTION Bounds_Problem
  ; [sparrow-json.adb:832:4]
; ============================================================
define {ptr, ptr} @sparrow__json__bounds_problem_s2930843696(ptr nonnull readonly nocapture dereferenceable(94) %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %unit_s12119 = getelementptr i8, ptr %__frame_base, i64 0  ; Unit in the activation record
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1025, label %L1024, !prof !1  ; stack extent probe
L1024:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1025
L1025:
  ; Frame for nested function access
  %rule_of_s12118 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-json.adb:834:7]
  ; CONST Unit : {ptr, ptr}
  ; [sparrow-json.adb:835:10]
  ; CASE expression
  ; -- evaluate selecting expression
  %t6 = getelementptr i8, ptr %rule_of_s12118, i64 69  ; field
  %t7 = load i8, ptr %t6  ; .Of_Shape
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t7, label %L1029 [ i8 0, label %L1027 i8 4, label %L1028 ]
  ; -- CASE expression alternatives
L1027:
  %t8 = getelementptr [5 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  br label %L1030
L1030:
  br label %L1026
L1028:
  %t11 = getelementptr [8 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd19, 1
  br label %L1031
L1031:
  br label %L1026
L1029:
  %t14 = getelementptr [7 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.15 = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat.16 = insertvalue {ptr, ptr} %fat.data.15, ptr @.bnd20, 1
  br label %L1032
L1032:
  br label %L1026
L1026:
  %t17 = phi {ptr, ptr} [ %fat, %L1030 ], [ %fat.13, %L1031 ], [ %fat.16, %L1032 ]
  %a.data = extractvalue {ptr, ptr} %t17, 0
  %a.bounds = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t24 = sext i32 %a1.first to i64
  %t25 = sext i32 %a1.last to i64
  %t26 = sub i64 %t25, %t24
  %t27 = add i64 %t26, 1
  %t28 = icmp sgt i64 %t24, %t25
  %t29 = select i1 %t28, i64 0, i64 %t27
  %stack.now.30 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.31 = ptrtoint ptr %stack.now.30 to i64
  %frame.reaches = sub i64 %stack.now.addr.31, %t29  ; where this frame reaches
  %stack.floor.33 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.34 = icmp ugt i64 %frame.reaches, %stack.floor.33
  br i1 %stack.fits.34, label %L1034, label %L1033, !prof !1  ; stack extent probe
L1033:
  call void @__ada_stack_check(i64 %t29)  ; storage exhaustion check
  br label %L1034
L1034:
  %t35 = alloca i8, i64 %t29, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t35)
  call void @llvm.memcpy.p0.p0.i64(ptr %t35, ptr %a.data, i64 %t29, i1 false)
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.37
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.38
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.40, ptr %unit_s12119
  store i1 true, ptr @units_s12120.elab  ; Units body elaborated
  ; [sparrow-json.adb:842:7]
  ; IF statement
  ; -- evaluate condition
  %t42 = getelementptr i8, ptr %rule_of_s12118, i64 74  ; field
  %t43 = load i32, ptr %t42  ; .Longest
  %t44 = add i32 0, 2147483647  ; Last'LAST
  %t45 = icmp eq i32 %t43, %t44
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L1036, label %L1037  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1036:
  ; [sparrow-json.adb:843:10]
  ; RETURN from Bounds_Problem
  %t48 = getelementptr [19 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd21, 1
  ; apply Units (function)
  %t52 = getelementptr i8, ptr %rule_of_s12118, i64 70  ; field
  %t53 = load i32, ptr %t52  ; .Shortest
  %t54 = call {ptr, ptr} @units_s12120(ptr %__frame_base, i32 %t53)
  %a.bounds.55 = extractvalue {ptr, ptr} %fat.50, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %a.data.60 = extractvalue {ptr, ptr} %fat.50, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %a.data.66 = extractvalue {ptr, ptr} %t54, 0
  %t67 = sext i32 %a1.first.57 to i64
  %t68 = sext i32 %a1.last.59 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t73 = sext i32 %a1.first.63 to i64
  %t74 = sext i32 %a1.last.65 to i64
  %t75 = sub i64 %t74, %t73
  %t76 = add i64 %t75, 1
  %t77 = icmp sgt i64 %t73, %t74
  %t78 = select i1 %t77, i64 0, i64 %t76
  %t79 = add i64 %t72, %t78
  %t80 = icmp eq i64 %t72, 0
  %t81 = select i1 %t80, i32 %a1.first.63, i32 %a1.first.57  ; result low (null-left → right's low)
  %t82 = sext i32 %t81 to i64
  %t83 = add i64 %t82, %t79
  %t84 = sub i64 %t83, 1  ; low + total_len - 1
  %t85 = sext i32 %a1.last.65 to i64
  %t86 = select i1 %t80, i64 %t85, i64 %t84  ; result high (null-left → right's high)
  %t87 = icmp ne i64 %t79, 0
  %t89 = sext i32 2147483647 to i64
  %t90 = icmp sgt i64 %t86, %t89
  %t91 = and i1 %t90, %t87  ; upper-bound check (non-null result)
  br i1 %t91, label %L1038, label %L1039, !prof !0
L1038:
  br label %L1040
L1040:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t92)  ; catenation result upper bound exceeds index subtype
  unreachable
L1039:
  %a.block.bytes = add i64 %t79, 8  ; bounds and elements together
  %a.bounds.94 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.95 = getelementptr i8, ptr %a.bounds.94, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.95, ptr %a.data.60, i64 %t72, i1 false)
  %t96 = getelementptr i8, ptr %a.data.95, i64 %t72
  call void @llvm.memcpy.p0.p0.i64(ptr %t96, ptr %a.data.66, i64 %t78, i1 false)
  %t97 = trunc i64 %t86 to i32
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  store i32 %t81, ptr %a1.first.addr.98
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  store i32 %t97, ptr %a1.last.addr.99
  %fat.data.100 = insertvalue {ptr, ptr} undef, ptr %a.data.95, 0
  %fat.101 = insertvalue {ptr, ptr} %fat.data.100, ptr %a.bounds.94, 1
  ret {ptr, ptr} %fat.101

  ; -- ELSIF #1
  ; [sparrow-json.adb:844:7]
L1037:
  %t103 = getelementptr i8, ptr %rule_of_s12118, i64 70  ; field
  %t104 = load i32, ptr %t103  ; .Shortest
  %t105 = add i32 0, 0
  %t106 = icmp eq i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L1041, label %L1042  ; ELSIF cond
L1041:
  ; [sparrow-json.adb:845:10]
  ; RETURN from Bounds_Problem
  %t109 = getelementptr [18 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %t109, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr @.bnd22, 1
  ; apply Units (function)
  %t113 = getelementptr i8, ptr %rule_of_s12118, i64 74  ; field
  %t114 = load i32, ptr %t113  ; .Longest
  %t115 = call {ptr, ptr} @units_s12120(ptr %__frame_base, i32 %t114)
  %a.bounds.116 = extractvalue {ptr, ptr} %fat.111, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %a.data.121 = extractvalue {ptr, ptr} %fat.111, 0
  %a.bounds.122 = extractvalue {ptr, ptr} %t115, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds.122, i32 0
  %a1.first.124 = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.122, i32 1
  %a1.last.126 = load i32, ptr %a1.last.addr.125
  %a.data.127 = extractvalue {ptr, ptr} %t115, 0
  %t128 = sext i32 %a1.first.118 to i64
  %t129 = sext i32 %a1.last.120 to i64
  %t130 = sub i64 %t129, %t128
  %t131 = add i64 %t130, 1
  %t132 = icmp sgt i64 %t128, %t129
  %t133 = select i1 %t132, i64 0, i64 %t131
  %t134 = sext i32 %a1.first.124 to i64
  %t135 = sext i32 %a1.last.126 to i64
  %t136 = sub i64 %t135, %t134
  %t137 = add i64 %t136, 1
  %t138 = icmp sgt i64 %t134, %t135
  %t139 = select i1 %t138, i64 0, i64 %t137
  %t140 = add i64 %t133, %t139
  %t141 = icmp eq i64 %t133, 0
  %t142 = select i1 %t141, i32 %a1.first.124, i32 %a1.first.118  ; result low (null-left → right's low)
  %t143 = sext i32 %t142 to i64
  %t144 = add i64 %t143, %t140
  %t145 = sub i64 %t144, 1  ; low + total_len - 1
  %t146 = sext i32 %a1.last.126 to i64
  %t147 = select i1 %t141, i64 %t146, i64 %t145  ; result high (null-left → right's high)
  %t148 = icmp ne i64 %t140, 0
  %t150 = sext i32 2147483647 to i64
  %t151 = icmp sgt i64 %t147, %t150
  %t152 = and i1 %t151, %t148  ; upper-bound check (non-null result)
  br i1 %t152, label %L1043, label %L1044, !prof !0
L1043:
  br label %L1040  ; catenation result upper bound exceeds index subtype
L1044:
  %a.block.bytes.153 = add i64 %t140, 8  ; bounds and elements together
  %a.bounds.154 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.153)
  %a.data.155 = getelementptr i8, ptr %a.bounds.154, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.155, ptr %a.data.121, i64 %t133, i1 false)
  %t156 = getelementptr i8, ptr %a.data.155, i64 %t133
  call void @llvm.memcpy.p0.p0.i64(ptr %t156, ptr %a.data.127, i64 %t139, i1 false)
  %t157 = trunc i64 %t147 to i32
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.154, i32 0
  store i32 %t142, ptr %a1.first.addr.158
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.154, i32 1
  store i32 %t157, ptr %a1.last.addr.159
  %fat.data.160 = insertvalue {ptr, ptr} undef, ptr %a.data.155, 0
  %fat.161 = insertvalue {ptr, ptr} %fat.data.160, ptr %a.bounds.154, 1
  ret {ptr, ptr} %fat.161
L1042:
  ; -- ELSE branch
  ; [sparrow-json.adb:847:10]
  ; RETURN from Bounds_Problem
  %t162 = getelementptr [10 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.163 = insertvalue {ptr, ptr} undef, ptr %t162, 0
  %fat.164 = insertvalue {ptr, ptr} %fat.data.163, ptr @.bnd23, 1
  ; apply Image (function)
  %t166 = getelementptr i8, ptr %rule_of_s12118, i64 70  ; field
  %t167 = load i32, ptr %t166  ; .Shortest
  %t168 = call {ptr, ptr} @sparrow__json__image_s4000210170(i32 %t167)
  %t169 = getelementptr [4 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %t169, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr @.bnd24, 1
  ; apply Units (function)
  %t173 = getelementptr i8, ptr %rule_of_s12118, i64 74  ; field
  %t174 = load i32, ptr %t173  ; .Longest
  %t175 = call {ptr, ptr} @units_s12120(ptr %__frame_base, i32 %t174)
  %a.bounds.176 = extractvalue {ptr, ptr} %fat.164, 1
  %a1.first.addr.177 = getelementptr inbounds i32, ptr %a.bounds.176, i32 0
  %a1.first.178 = load i32, ptr %a1.first.addr.177
  %a1.last.addr.179 = getelementptr inbounds i32, ptr %a.bounds.176, i32 1
  %a1.last.180 = load i32, ptr %a1.last.addr.179
  %a.data.181 = extractvalue {ptr, ptr} %fat.164, 0
  %a.bounds.182 = extractvalue {ptr, ptr} %t168, 1
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.182, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.182, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  %a.data.187 = extractvalue {ptr, ptr} %t168, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %fat.171, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %a.data.193 = extractvalue {ptr, ptr} %fat.171, 0
  %a.bounds.194 = extractvalue {ptr, ptr} %t175, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %a.data.199 = extractvalue {ptr, ptr} %t175, 0
  %t200 = sext i32 %a1.first.178 to i64
  %t201 = sext i32 %a1.last.180 to i64
  %t202 = sub i64 %t201, %t200
  %t203 = add i64 %t202, 1
  %t204 = icmp sgt i64 %t200, %t201
  %t205 = select i1 %t204, i64 0, i64 %t203
  %t206 = sext i32 %a1.first.184 to i64
  %t207 = sext i32 %a1.last.186 to i64
  %t208 = sub i64 %t207, %t206
  %t209 = add i64 %t208, 1
  %t210 = icmp sgt i64 %t206, %t207
  %t211 = select i1 %t210, i64 0, i64 %t209
  %t212 = add i64 %t205, %t211
  %t213 = sext i32 %a1.first.190 to i64
  %t214 = sext i32 %a1.last.192 to i64
  %t215 = sub i64 %t214, %t213
  %t216 = add i64 %t215, 1
  %t217 = icmp sgt i64 %t213, %t214
  %t218 = select i1 %t217, i64 0, i64 %t216
  %t219 = add i64 %t212, %t218
  %t220 = sext i32 %a1.first.196 to i64
  %t221 = sext i32 %a1.last.198 to i64
  %t222 = sub i64 %t221, %t220
  %t223 = add i64 %t222, 1
  %t224 = icmp sgt i64 %t220, %t221
  %t225 = select i1 %t224, i64 0, i64 %t223
  %t226 = add i64 %t219, %t225
  %t227 = icmp eq i64 %t205, 0
  %t228 = select i1 %t227, i32 %a1.first.184, i32 %a1.first.178  ; result low (null-left → right's low)
  %t229 = icmp eq i64 %t212, 0
  %t230 = select i1 %t229, i32 %a1.first.190, i32 %t228  ; result low (null-left → right's low)
  %t231 = icmp eq i64 %t219, 0
  %t232 = select i1 %t231, i32 %a1.first.196, i32 %t230  ; result low (null-left → right's low)
  %t233 = sext i32 %t232 to i64
  %t234 = add i64 %t233, %t226
  %t235 = sub i64 %t234, 1  ; low + total_len - 1
  %t236 = sext i32 %a1.last.198 to i64
  %t237 = select i1 %t231, i64 %t236, i64 %t235  ; result high (null-left → right's high)
  %t238 = icmp ne i64 %t226, 0
  %t240 = sext i32 2147483647 to i64
  %t241 = icmp sgt i64 %t237, %t240
  %t242 = and i1 %t241, %t238  ; upper-bound check (non-null result)
  br i1 %t242, label %L1045, label %L1046, !prof !0
L1045:
  br label %L1040  ; catenation result upper bound exceeds index subtype
L1046:
  %a.block.bytes.243 = add i64 %t226, 8  ; bounds and elements together
  %a.bounds.244 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.243)
  %a.data.245 = getelementptr i8, ptr %a.bounds.244, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.245, ptr %a.data.181, i64 %t205, i1 false)
  %t246 = getelementptr i8, ptr %a.data.245, i64 %t205
  call void @llvm.memcpy.p0.p0.i64(ptr %t246, ptr %a.data.187, i64 %t211, i1 false)
  %t247 = add i64 %t205, %t211  ; past operand 2
  %t248 = getelementptr i8, ptr %a.data.245, i64 %t247
  call void @llvm.memcpy.p0.p0.i64(ptr %t248, ptr %a.data.193, i64 %t218, i1 false)
  %t249 = add i64 %t247, %t218  ; past operand 3
  %t250 = getelementptr i8, ptr %a.data.245, i64 %t249
  call void @llvm.memcpy.p0.p0.i64(ptr %t250, ptr %a.data.199, i64 %t225, i1 false)
  %t251 = trunc i64 %t237 to i32
  %a1.first.addr.252 = getelementptr inbounds i32, ptr %a.bounds.244, i32 0
  store i32 %t232, ptr %a1.first.addr.252
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.244, i32 1
  store i32 %t251, ptr %a1.last.addr.253
  %fat.data.254 = insertvalue {ptr, ptr} undef, ptr %a.data.245, 0
  %fat.255 = insertvalue {ptr, ptr} %fat.data.254, ptr %a.bounds.244, 1
  ret {ptr, ptr} %fat.255
  ; -- END IF
L1035:
  br label %L1047
L1047:
  %t256 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t256)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Units (nested)
  ; [sparrow-json.adb:840:7]
; ============================================================
define internal {ptr, ptr} @units_s12120(ptr %__parent_frame, i32 %p0) inlinehint {
entry:
  %count_s12121 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1049, label %L1048, !prof !1  ; stack extent probe
L1048:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1049
L1049:
  %__frame.unit_s12119 = getelementptr i8, ptr %__parent_frame, i64 0
  store i32 %p0, ptr %count_s12121
  ; [sparrow-json.adb:840:76]
  ; RETURN from Units
  ; apply Image (function)
  %t5 = load i32, ptr %count_s12121, !range !9
  %t6 = call {ptr, ptr} @sparrow__json__image_s4000210170(i32 %t5)
  %t7 = load {ptr, ptr}, ptr %__frame.unit_s12119
  ; [sparrow-json.adb:840:79]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t8 = load i32, ptr %count_s12121, !range !9
  %t9 = add i32 0, 1
  %t10 = icmp eq i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L1051, label %L1052  ; IF expression condition
L1051:
  %t13 = getelementptr [0 x i8], ptr @.str25, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  br label %L1053
L1053:
  br label %L1050
L1052:
  %t16 = getelementptr [1 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd26, 1
  br label %L1054
L1054:
  br label %L1050
L1050:
  %t19 = phi {ptr, ptr} [ %fat, %L1053 ], [ %fat.18, %L1054 ]
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds.26 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data.31 = extractvalue {ptr, ptr} %t7, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %a.data.37 = extractvalue {ptr, ptr} %t19, 0
  %t38 = sext i32 %a1.first to i64
  %t39 = sext i32 %a1.last to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = sext i32 %a1.first.28 to i64
  %t45 = sext i32 %a1.last.30 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = add i64 %t43, %t49
  %t51 = sext i32 %a1.first.34 to i64
  %t52 = sext i32 %a1.last.36 to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = add i64 %t50, %t56
  %t58 = icmp eq i64 %t43, 0
  %t59 = select i1 %t58, i32 %a1.first.28, i32 %a1.first  ; result low (null-left → right's low)
  %t60 = icmp eq i64 %t50, 0
  %t61 = select i1 %t60, i32 %a1.first.34, i32 %t59  ; result low (null-left → right's low)
  %t62 = sext i32 %t61 to i64
  %t63 = add i64 %t62, %t57
  %t64 = sub i64 %t63, 1  ; low + total_len - 1
  %t65 = sext i32 %a1.last.36 to i64
  %t66 = select i1 %t60, i64 %t65, i64 %t64  ; result high (null-left → right's high)
  %t67 = icmp ne i64 %t57, 0
  %t69 = sext i32 2147483647 to i64
  %t70 = icmp sgt i64 %t66, %t69
  %t71 = and i1 %t70, %t67  ; upper-bound check (non-null result)
  br i1 %t71, label %L1055, label %L1056, !prof !0
L1055:
  br label %L1057
L1057:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t72)  ; catenation result upper bound exceeds index subtype
  unreachable
L1056:
  %a.block.bytes = add i64 %t57, 8  ; bounds and elements together
  %a.bounds.74 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.75 = getelementptr i8, ptr %a.bounds.74, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.75, ptr %a.data, i64 %t43, i1 false)
  %t76 = getelementptr i8, ptr %a.data.75, i64 %t43
  call void @llvm.memcpy.p0.p0.i64(ptr %t76, ptr %a.data.31, i64 %t49, i1 false)
  %t77 = add i64 %t43, %t49  ; past operand 2
  %t78 = getelementptr i8, ptr %a.data.75, i64 %t77
  call void @llvm.memcpy.p0.p0.i64(ptr %t78, ptr %a.data.37, i64 %t56, i1 false)
  %t79 = trunc i64 %t66 to i32
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  store i32 %t61, ptr %a1.first.addr.80
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  store i32 %t79, ptr %a1.last.addr.81
  %fat.data.82 = insertvalue {ptr, ptr} undef, ptr %a.data.75, 0
  %fat.83 = insertvalue {ptr, ptr} %fat.data.82, ptr %a.bounds.74, 1
  ret {ptr, ptr} %fat.83
}


; ============================================================
; FUNCTION Problem
  ; [sparrow-json.adb:851:4]
; ============================================================
define {ptr, ptr} @sparrow__json__problem_s3900233084(ptr nonnull readonly nocapture %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %rules_s12123 = alloca {ptr, ptr}
  %from_s12124 = alloca i32
  %checked__component_s12125 = alloca ptr  ; the component this iteration names
  %t33 = alloca i64  ; which component the iteration is at
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.55 = alloca { ptr, i64, i64 }
  %path_s12127 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.116 = alloca [2 x i32]  ; bounds for 1 dims
  %item_s12128 = alloca i32
  %size_s12129 = alloca i32
  %ss.mark.308 = alloca { ptr, i64, i64 }
  %number_s12130 = alloca i64
  %whole_s12131 = alloca i8, align 4
  %t313 = alloca i64  ; copy-in/copy-out temp
  %t316 = alloca i8  ; copy-in/copy-out temp
  %t437 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1059, label %L1058, !prof !1  ; stack extent probe
L1058:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1059
L1059:
  %this_s12122 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %rules_s12123
  store i32 %p2, ptr %from_s12124
  ; [sparrow-json.adb:853:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind_Of (function)
  %t6 = load i32, ptr %from_s12124, !range !7
  %t7 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12122, i32 %t6)
  %t9 = icmp ne i8 %t7, 6
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1061, label %L1062  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1061:
  ; [sparrow-json.adb:854:10]
  ; RETURN from Problem
  %t12 = getelementptr [30 x i8], ptr @.str27, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd27, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = mul i64 %t26, 1
  %a.block.bytes = add i64 %t27, 8  ; bounds and elements together
  %a.bounds.29 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.30 = getelementptr i8, ptr %a.bounds.29, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.29, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.30, ptr %a.data, i64 %t27, i1 false)
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %a.data.30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr %a.bounds.29, 1
  ret {ptr, ptr} %fat.32
L1062:
  br label %L1060
  ; -- END IF
L1060:
  ; [sparrow-json.adb:856:7]
  ; FOR Checked OF  ... LOOP
  ; -- where the component Checked names lives
  ; -- the array, evaluated once
  %t34 = load {ptr, ptr}, ptr %rules_s12123
  %a.data.35 = extractvalue {ptr, ptr} %t34, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t41 = sext i32 %a1.first.38 to i64
  %t42 = sext i32 %a1.last.40 to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %Checked.last = sub i64 %t46, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Checked.none = icmp sle i64 %t46, 0
  br i1 %Checked.none, label %L1066, label %L1063, !prof !5  ; -> loop.exit / loop.init
L1063:
  store i64 0, ptr %t33
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1064
L1064:
  %t51 = load i64, ptr %t33
  %a.elt.addr = getelementptr inbounds [94 x i8], ptr %a.data.35, i64 %t51  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %checked__component_s12125  ; the component this iteration names
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-json.adb:857:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.56 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.56, ptr %ss.mark.55
  ; [sparrow-json.adb:858:13]
  ; CONST Path : {ptr, ptr}
  ; apply Str_UTF8 (type conversion)
  %t57 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t58 = getelementptr i8, ptr %t57, i64 0  ; field
  %t59 = add i32 0, 1
  %t60 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t61 = getelementptr i8, ptr %t60, i64 64  ; field
  %t62 = load i32, ptr %t61  ; .Path_Length
  %t65 = icmp slt i32 %t59, 1
  %t66 = icmp sgt i32 %t59, 64
  %t67 = or i1 %t65, %t66
  %t68 = icmp slt i32 %t62, 1
  %t69 = or i1 %t67, %t68
  %t70 = icmp sgt i32 %t62, 64
  %t71 = or i1 %t69, %t70
  %t72 = icmp sle i32 %t59, %t62
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L1067, label %L1068, !prof !0
L1067:
  br label %L1069
L1069:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t74)  ; slice bound outside array
  unreachable
L1068:
  %t75 = sub i32 %t59, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t58, i32 %t75  ; &A (slice'FIRST)
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t59, ptr %a1.first.addr.78
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t62, ptr %a1.last.addr.79
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr %a.bounds.slot, 1
  %a.bounds.82 = extractvalue {ptr, ptr} %fat.81, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t89 = icmp sle i32 %a1.first.84, %a1.last.86
  %t90 = icmp slt i32 %a1.first.84, 1
  %t91 = icmp sgt i32 %a1.first.84, 2147483647
  %t92 = or i1 %t90, %t91  ; low bound outside index subtype
  %t93 = icmp slt i32 %a1.last.86, 1
  %t94 = icmp sgt i32 %a1.last.86, 2147483647
  %t95 = or i1 %t93, %t94  ; high bound outside index subtype
  %t96 = or i1 %t92, %t95
  %t97 = and i1 %t89, %t96  ; non-null dim bound outside index subtype
  br i1 %t97, label %L1070, label %L1071, !prof !0
L1070:
  br label %L1069  ; array bound outside target index subtype
L1071:
  %a.data.98 = extractvalue {ptr, ptr} %fat.81, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.81, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = sext i32 %a1.first.101 to i64
  %t105 = sext i32 %a1.last.103 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %stack.now.110 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.111 = ptrtoint ptr %stack.now.110 to i64
  %frame.reaches = sub i64 %stack.now.addr.111, %t109  ; where this frame reaches
  %stack.floor.113 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.114 = icmp ugt i64 %frame.reaches, %stack.floor.113
  br i1 %stack.fits.114, label %L1073, label %L1072, !prof !1  ; stack extent probe
L1072:
  call void @__ada_stack_check(i64 %t109)  ; storage exhaustion check
  br label %L1073
L1073:
  %t115 = alloca i8, i64 %t109, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t115)
  call void @llvm.memcpy.p0.p0.i64(ptr %t115, ptr %a.data.98, i64 %t109, i1 false)
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.slot.116, i32 0
  store i32 %a1.first.101, ptr %a1.first.addr.117
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.slot.116, i32 1
  store i32 %a1.last.103, ptr %a1.last.addr.118
  %fat.data.119 = insertvalue {ptr, ptr} undef, ptr %t115, 0
  %fat.120 = insertvalue {ptr, ptr} %fat.data.119, ptr %a.bounds.slot.116, 1
  store {ptr, ptr} %fat.120, ptr %path_s12127
  ; [sparrow-json.adb:859:13]
  ; CONST Item : i32
  ; apply Find (function)
  %t122 = load {ptr, ptr}, ptr %path_s12127
  %t123 = load i32, ptr %from_s12124, !range !7
  %t124 = call i32 @sparrow__json__find_s2785186249(ptr %this_s12122, {ptr, ptr} %t122, i32 %t123)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t124, ptr %item_s12128
  ; [sparrow-json.adb:860:13]
  ; VAR Size : i32
  ; [sparrow-json.adb:862:13]
  ; IF statement
  ; -- evaluate condition
  %t125 = load i32, ptr %item_s12128, !range !7
  %t127 = icmp eq i32 %t125, 0
  %t128 = zext i1 %t127 to i8
  %t129 = icmp ne i8 %t128, 0
  br label %Lorelse_check1077
Lorelse_check1077:
  br i1 %t129, label %Lorelse_done1076, label %Lorelse_right1075
Lorelse_right1075:
  ; apply Kind_Of (function)
  %t131 = load i32, ptr %item_s12128, !range !7
  %t132 = call i8 @sparrow__json__kind_of_s2843593631(ptr %this_s12122, i32 %t131)
  %t134 = icmp eq i8 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Landthen_check1080
Landthen_check1080:
  br i1 %t136, label %Landthen_right1078, label %Landthen_done1079
Landthen_right1078:
  %t137 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t138 = getelementptr i8, ptr %t137, i64 69  ; field
  %t139 = load i8, ptr %t138  ; .Of_Shape
  %t141 = icmp ne i8 %t139, 6
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br label %Landthen_merge1081
Landthen_merge1081:
  br label %Landthen_done1079
Landthen_done1079:
  %t144 = phi i1 [ false, %Landthen_check1080 ], [ %t143, %Landthen_merge1081 ]
  %t145 = zext i1 %t144 to i8
  %t146 = icmp ne i8 %t145, 0
  br label %Lorelse_merge1082
Lorelse_merge1082:
  br label %Lorelse_done1076
Lorelse_done1076:
  %t147 = phi i1 [ true, %Lorelse_check1077 ], [ %t146, %Lorelse_merge1082 ]
  %t148 = zext i1 %t147 to i8
  %t149 = icmp ne i8 %t148, 0
  br i1 %t149, label %L1083, label %L1084  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1083:
  ; [sparrow-json.adb:864:16]
  ; IF statement
  ; -- evaluate condition
  %t150 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t151 = getelementptr i8, ptr %t150, i64 68  ; field
  %t152 = load i8, ptr %t151  ; .Needed
  %t153 = icmp ne i8 %t152, 0
  br i1 %t153, label %L1086, label %L1087  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1086:
  ; [sparrow-json.adb:865:19]
  ; RETURN from Problem
  %t154 = load {ptr, ptr}, ptr %path_s12127
  %t155 = getelementptr [10 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.156 = insertvalue {ptr, ptr} undef, ptr %t155, 0
  %fat.157 = insertvalue {ptr, ptr} %fat.data.156, ptr @.bnd28, 1
  %a.bounds.158 = extractvalue {ptr, ptr} %t154, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %a.data.163 = extractvalue {ptr, ptr} %t154, 0
  %a.bounds.164 = extractvalue {ptr, ptr} %fat.157, 1
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.164, i32 0
  %a1.first.166 = load i32, ptr %a1.first.addr.165
  %a1.last.addr.167 = getelementptr inbounds i32, ptr %a.bounds.164, i32 1
  %a1.last.168 = load i32, ptr %a1.last.addr.167
  %a.data.169 = extractvalue {ptr, ptr} %fat.157, 0
  %t170 = sext i32 %a1.first.160 to i64
  %t171 = sext i32 %a1.last.162 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %t176 = sext i32 %a1.first.166 to i64
  %t177 = sext i32 %a1.last.168 to i64
  %t178 = sub i64 %t177, %t176
  %t179 = add i64 %t178, 1
  %t180 = icmp sgt i64 %t176, %t177
  %t181 = select i1 %t180, i64 0, i64 %t179
  %t182 = add i64 %t175, %t181
  %t183 = icmp eq i64 %t175, 0
  %t184 = select i1 %t183, i32 %a1.first.166, i32 %a1.first.160  ; result low (null-left → right's low)
  %t185 = sext i32 %t184 to i64
  %t186 = add i64 %t185, %t182
  %t187 = sub i64 %t186, 1  ; low + total_len - 1
  %t188 = sext i32 %a1.last.168 to i64
  %t189 = select i1 %t183, i64 %t188, i64 %t187  ; result high (null-left → right's high)
  %t190 = icmp ne i64 %t182, 0
  %t192 = sext i32 2147483647 to i64
  %t193 = icmp sgt i64 %t189, %t192
  %t194 = and i1 %t193, %t190  ; upper-bound check (non-null result)
  br i1 %t194, label %L1088, label %L1089, !prof !0
L1088:
  br label %L1069  ; catenation result upper bound exceeds index subtype
L1089:
  %a.block.bytes.195 = add i64 %t182, 8  ; bounds and elements together
  %a.bounds.196 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.195)
  %a.data.197 = getelementptr i8, ptr %a.bounds.196, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.197, ptr %a.data.163, i64 %t175, i1 false)
  %t198 = getelementptr i8, ptr %a.data.197, i64 %t175
  call void @llvm.memcpy.p0.p0.i64(ptr %t198, ptr %a.data.169, i64 %t181, i1 false)
  %t199 = trunc i64 %t189 to i32
  %a1.first.addr.200 = getelementptr inbounds i32, ptr %a.bounds.196, i32 0
  store i32 %t184, ptr %a1.first.addr.200
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.196, i32 1
  store i32 %t199, ptr %a1.last.addr.201
  %fat.data.202 = insertvalue {ptr, ptr} undef, ptr %a.data.197, 0
  %fat.203 = insertvalue {ptr, ptr} %fat.data.202, ptr %a.bounds.196, 1
  ret {ptr, ptr} %fat.203
L1087:
  br label %L1085
  ; -- END IF
L1085:
  br label %L1074

  ; -- ELSIF #1
  ; [sparrow-json.adb:867:13]
L1084:
  ; apply Fits (function)
  %t205 = load i32, ptr %item_s12128, !range !7
  %t206 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t207 = getelementptr i8, ptr %t206, i64 69  ; field
  %t208 = load i8, ptr %t207  ; .Of_Shape
  %t209 = call i8 @sparrow__json__fits_s2366767181(ptr %this_s12122, i32 %t205, i8 %t208)
  %t211 = icmp ne i8 %t209, 0
  %t212 = xor i1 %t211, 1
  %t210 = zext i1 %t212 to i8
  %t213 = icmp ne i8 %t210, 0
  br i1 %t213, label %L1090, label %L1091  ; ELSIF cond
L1090:
  ; [sparrow-json.adb:868:16]
  ; RETURN from Problem
  %t214 = load {ptr, ptr}, ptr %path_s12127
  %t215 = getelementptr [10 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.216 = insertvalue {ptr, ptr} undef, ptr %t215, 0
  %fat.217 = insertvalue {ptr, ptr} %fat.data.216, ptr @.bnd29, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Shape_Name (function)
  %t218 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t219 = getelementptr i8, ptr %t218, i64 69  ; field
  %t220 = load i8, ptr %t219  ; .Of_Shape
  %t221 = call {ptr, ptr} @sparrow__json__shape_name_s2789376225(i8 %t220)
  %a.bounds.222 = extractvalue {ptr, ptr} %t221, 1
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  %a1.first.224 = load i32, ptr %a1.first.addr.223
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.222, i32 1
  %a1.last.226 = load i32, ptr %a1.last.addr.225
  %t229 = icmp sle i32 %a1.first.224, %a1.last.226
  %t230 = icmp slt i32 %a1.first.224, 1
  %t231 = icmp sgt i32 %a1.first.224, 2147483647
  %t232 = or i1 %t230, %t231  ; low bound outside index subtype
  %t233 = icmp slt i32 %a1.last.226, 1
  %t234 = icmp sgt i32 %a1.last.226, 2147483647
  %t235 = or i1 %t233, %t234  ; high bound outside index subtype
  %t236 = or i1 %t232, %t235
  %t237 = and i1 %t229, %t236  ; non-null dim bound outside index subtype
  br i1 %t237, label %L1092, label %L1093, !prof !0
L1092:
  br label %L1069  ; array bound outside target index subtype
L1093:
  %a.bounds.238 = extractvalue {ptr, ptr} %t214, 1
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %a.bounds.238, i32 0
  %a1.first.240 = load i32, ptr %a1.first.addr.239
  %a1.last.addr.241 = getelementptr inbounds i32, ptr %a.bounds.238, i32 1
  %a1.last.242 = load i32, ptr %a1.last.addr.241
  %a.data.243 = extractvalue {ptr, ptr} %t214, 0
  %a.bounds.244 = extractvalue {ptr, ptr} %fat.217, 1
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.244, i32 0
  %a1.first.246 = load i32, ptr %a1.first.addr.245
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.244, i32 1
  %a1.last.248 = load i32, ptr %a1.last.addr.247
  %a.data.249 = extractvalue {ptr, ptr} %fat.217, 0
  %a.bounds.250 = extractvalue {ptr, ptr} %t221, 1
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.250, i32 0
  %a1.first.252 = load i32, ptr %a1.first.addr.251
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.250, i32 1
  %a1.last.254 = load i32, ptr %a1.last.addr.253
  %a.data.255 = extractvalue {ptr, ptr} %t221, 0
  %t256 = sext i32 %a1.first.240 to i64
  %t257 = sext i32 %a1.last.242 to i64
  %t258 = sub i64 %t257, %t256
  %t259 = add i64 %t258, 1
  %t260 = icmp sgt i64 %t256, %t257
  %t261 = select i1 %t260, i64 0, i64 %t259
  %t262 = sext i32 %a1.first.246 to i64
  %t263 = sext i32 %a1.last.248 to i64
  %t264 = sub i64 %t263, %t262
  %t265 = add i64 %t264, 1
  %t266 = icmp sgt i64 %t262, %t263
  %t267 = select i1 %t266, i64 0, i64 %t265
  %t268 = add i64 %t261, %t267
  %t269 = sext i32 %a1.first.252 to i64
  %t270 = sext i32 %a1.last.254 to i64
  %t271 = sub i64 %t270, %t269
  %t272 = add i64 %t271, 1
  %t273 = icmp sgt i64 %t269, %t270
  %t274 = select i1 %t273, i64 0, i64 %t272
  %t275 = add i64 %t268, %t274
  %t276 = icmp eq i64 %t261, 0
  %t277 = select i1 %t276, i32 %a1.first.246, i32 %a1.first.240  ; result low (null-left → right's low)
  %t278 = icmp eq i64 %t268, 0
  %t279 = select i1 %t278, i32 %a1.first.252, i32 %t277  ; result low (null-left → right's low)
  %t280 = sext i32 %t279 to i64
  %t281 = add i64 %t280, %t275
  %t282 = sub i64 %t281, 1  ; low + total_len - 1
  %t283 = sext i32 %a1.last.254 to i64
  %t284 = select i1 %t278, i64 %t283, i64 %t282  ; result high (null-left → right's high)
  %t285 = icmp ne i64 %t275, 0
  %t287 = sext i32 2147483647 to i64
  %t288 = icmp sgt i64 %t284, %t287
  %t289 = and i1 %t288, %t285  ; upper-bound check (non-null result)
  br i1 %t289, label %L1094, label %L1095, !prof !0
L1094:
  br label %L1069  ; catenation result upper bound exceeds index subtype
L1095:
  %a.block.bytes.290 = add i64 %t275, 8  ; bounds and elements together
  %a.bounds.291 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.290)
  %a.data.292 = getelementptr i8, ptr %a.bounds.291, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.292, ptr %a.data.243, i64 %t261, i1 false)
  %t293 = getelementptr i8, ptr %a.data.292, i64 %t261
  call void @llvm.memcpy.p0.p0.i64(ptr %t293, ptr %a.data.249, i64 %t267, i1 false)
  %t294 = add i64 %t261, %t267  ; past operand 2
  %t295 = getelementptr i8, ptr %a.data.292, i64 %t294
  call void @llvm.memcpy.p0.p0.i64(ptr %t295, ptr %a.data.255, i64 %t274, i1 false)
  %t296 = trunc i64 %t284 to i32
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  store i32 %t279, ptr %a1.first.addr.297
  %a1.last.addr.298 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  store i32 %t296, ptr %a1.last.addr.298
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %a.data.292, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr %a.bounds.291, 1
  ret {ptr, ptr} %fat.300

  ; -- ELSIF #2
  ; [sparrow-json.adb:869:13]
L1091:
  %t301 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t302 = getelementptr i8, ptr %t301, i64 69  ; field
  %t303 = load i8, ptr %t302  ; .Of_Shape
  %t305 = icmp eq i8 %t303, 2
  %t306 = zext i1 %t305 to i8
  %t307 = icmp ne i8 %t306, 0
  br i1 %t307, label %L1096, label %L1097  ; ELSIF cond
L1096:
  ; [sparrow-json.adb:870:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.309 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.309, ptr %ss.mark.308
  ; [sparrow-json.adb:871:19]
  ; VAR Number : i64
  ; [sparrow-json.adb:872:19]
  ; VAR Whole : i8
  ; [sparrow-json.adb:874:19]
  ; CALL Get_Integer
  ; apply Get_Integer (procedure)
  %t311 = load i32, ptr %item_s12128, !range !7
  %t314 = load i64, ptr %number_s12130
  store i64 %t314, ptr %t313  ; copy-in
  %t317 = load i8, ptr %whole_s12131
  store i8 %t317, ptr %t316  ; copy-in
  call void @sparrow__json__get_integer_s2198352556(ptr %this_s12122, i32 %t311, ptr %t313, ptr %t316)
  %t318 = load i64, ptr %t313  ; copy-out
  store i64 %t318, ptr %number_s12130  ; OUT param copy-back
  %t319 = load i8, ptr %t316  ; copy-out
  %t322 = sext i8 %t319 to i32
  %t323 = icmp sge i32 %t322, 0
  %t324 = icmp sle i32 %t322, 1
  %t325 = and i1 %t323, %t324
  br i1 %t325, label %L1099, label %L1098, !prof !1
L1098:
  br label %L1069  ; bound check
L1099:
  store i8 %t319, ptr %whole_s12131  ; OUT param copy-back
  ; [sparrow-json.adb:875:19]
  ; IF statement
  ; -- evaluate condition
  %t326 = load i8, ptr %whole_s12131
  %t327 = icmp ne i8 %t326, 0
  br label %Landthen_check1103
Landthen_check1103:
  br i1 %t327, label %Landthen_right1101, label %Landthen_done1102
Landthen_right1101:
  %t328 = load i64, ptr %number_s12130
  %t329 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t330 = getelementptr i8, ptr %t329, i64 78  ; field
  %t331 = load i64, ptr %t330  ; .Least
  %t332 = icmp slt i64 %t328, %t331
  %t333 = zext i1 %t332 to i8
  %t334 = icmp ne i8 %t333, 0
  br label %Lorelse_check1106
Lorelse_check1106:
  br i1 %t334, label %Lorelse_done1105, label %Lorelse_right1104
Lorelse_right1104:
  %t335 = load i64, ptr %number_s12130
  %t336 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t337 = getelementptr i8, ptr %t336, i64 86  ; field
  %t338 = load i64, ptr %t337  ; .Most
  %t339 = icmp sgt i64 %t335, %t338
  %t340 = zext i1 %t339 to i8
  %t341 = icmp ne i8 %t340, 0
  br label %Lorelse_merge1107
Lorelse_merge1107:
  br label %Lorelse_done1105
Lorelse_done1105:
  %t342 = phi i1 [ true, %Lorelse_check1106 ], [ %t341, %Lorelse_merge1107 ]
  %t343 = zext i1 %t342 to i8
  %t344 = icmp ne i8 %t343, 0
  br label %Landthen_merge1108
Landthen_merge1108:
  br label %Landthen_done1102
Landthen_done1102:
  %t345 = phi i1 [ false, %Landthen_check1103 ], [ %t344, %Landthen_merge1108 ]
  %t346 = zext i1 %t345 to i8
  %t347 = icmp ne i8 %t346, 0
  br i1 %t347, label %L1109, label %L1110  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1109:
  ; [sparrow-json.adb:876:22]
  ; RETURN from Problem
  %t348 = load {ptr, ptr}, ptr %path_s12127
  %t349 = getelementptr [2 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.350 = insertvalue {ptr, ptr} undef, ptr %t349, 0
  %fat.351 = insertvalue {ptr, ptr} %fat.data.350, ptr @.bnd30, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Range_Problem (function)
  %t352 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t353 = call {ptr, ptr} @sparrow__json__range_problem_s2930843696(ptr %t352)
  %a.bounds.354 = extractvalue {ptr, ptr} %t353, 1
  %a1.first.addr.355 = getelementptr inbounds i32, ptr %a.bounds.354, i32 0
  %a1.first.356 = load i32, ptr %a1.first.addr.355
  %a1.last.addr.357 = getelementptr inbounds i32, ptr %a.bounds.354, i32 1
  %a1.last.358 = load i32, ptr %a1.last.addr.357
  %t361 = icmp sle i32 %a1.first.356, %a1.last.358
  %t362 = icmp slt i32 %a1.first.356, 1
  %t363 = icmp sgt i32 %a1.first.356, 2147483647
  %t364 = or i1 %t362, %t363  ; low bound outside index subtype
  %t365 = icmp slt i32 %a1.last.358, 1
  %t366 = icmp sgt i32 %a1.last.358, 2147483647
  %t367 = or i1 %t365, %t366  ; high bound outside index subtype
  %t368 = or i1 %t364, %t367
  %t369 = and i1 %t361, %t368  ; non-null dim bound outside index subtype
  br i1 %t369, label %L1111, label %L1112, !prof !0
L1111:
  br label %L1069  ; array bound outside target index subtype
L1112:
  %a.bounds.370 = extractvalue {ptr, ptr} %t348, 1
  %a1.first.addr.371 = getelementptr inbounds i32, ptr %a.bounds.370, i32 0
  %a1.first.372 = load i32, ptr %a1.first.addr.371
  %a1.last.addr.373 = getelementptr inbounds i32, ptr %a.bounds.370, i32 1
  %a1.last.374 = load i32, ptr %a1.last.addr.373
  %a.data.375 = extractvalue {ptr, ptr} %t348, 0
  %a.bounds.376 = extractvalue {ptr, ptr} %fat.351, 1
  %a1.first.addr.377 = getelementptr inbounds i32, ptr %a.bounds.376, i32 0
  %a1.first.378 = load i32, ptr %a1.first.addr.377
  %a1.last.addr.379 = getelementptr inbounds i32, ptr %a.bounds.376, i32 1
  %a1.last.380 = load i32, ptr %a1.last.addr.379
  %a.data.381 = extractvalue {ptr, ptr} %fat.351, 0
  %a.bounds.382 = extractvalue {ptr, ptr} %t353, 1
  %a1.first.addr.383 = getelementptr inbounds i32, ptr %a.bounds.382, i32 0
  %a1.first.384 = load i32, ptr %a1.first.addr.383
  %a1.last.addr.385 = getelementptr inbounds i32, ptr %a.bounds.382, i32 1
  %a1.last.386 = load i32, ptr %a1.last.addr.385
  %a.data.387 = extractvalue {ptr, ptr} %t353, 0
  %t388 = sext i32 %a1.first.372 to i64
  %t389 = sext i32 %a1.last.374 to i64
  %t390 = sub i64 %t389, %t388
  %t391 = add i64 %t390, 1
  %t392 = icmp sgt i64 %t388, %t389
  %t393 = select i1 %t392, i64 0, i64 %t391
  %t394 = sext i32 %a1.first.378 to i64
  %t395 = sext i32 %a1.last.380 to i64
  %t396 = sub i64 %t395, %t394
  %t397 = add i64 %t396, 1
  %t398 = icmp sgt i64 %t394, %t395
  %t399 = select i1 %t398, i64 0, i64 %t397
  %t400 = add i64 %t393, %t399
  %t401 = sext i32 %a1.first.384 to i64
  %t402 = sext i32 %a1.last.386 to i64
  %t403 = sub i64 %t402, %t401
  %t404 = add i64 %t403, 1
  %t405 = icmp sgt i64 %t401, %t402
  %t406 = select i1 %t405, i64 0, i64 %t404
  %t407 = add i64 %t400, %t406
  %t408 = icmp eq i64 %t393, 0
  %t409 = select i1 %t408, i32 %a1.first.378, i32 %a1.first.372  ; result low (null-left → right's low)
  %t410 = icmp eq i64 %t400, 0
  %t411 = select i1 %t410, i32 %a1.first.384, i32 %t409  ; result low (null-left → right's low)
  %t412 = sext i32 %t411 to i64
  %t413 = add i64 %t412, %t407
  %t414 = sub i64 %t413, 1  ; low + total_len - 1
  %t415 = sext i32 %a1.last.386 to i64
  %t416 = select i1 %t410, i64 %t415, i64 %t414  ; result high (null-left → right's high)
  %t417 = icmp ne i64 %t407, 0
  %t419 = sext i32 2147483647 to i64
  %t420 = icmp sgt i64 %t416, %t419
  %t421 = and i1 %t420, %t417  ; upper-bound check (non-null result)
  br i1 %t421, label %L1113, label %L1114, !prof !0
L1113:
  br label %L1069  ; catenation result upper bound exceeds index subtype
L1114:
  %a.block.bytes.422 = add i64 %t407, 8  ; bounds and elements together
  %a.bounds.423 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.422)
  %a.data.424 = getelementptr i8, ptr %a.bounds.423, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.424, ptr %a.data.375, i64 %t393, i1 false)
  %t425 = getelementptr i8, ptr %a.data.424, i64 %t393
  call void @llvm.memcpy.p0.p0.i64(ptr %t425, ptr %a.data.381, i64 %t399, i1 false)
  %t426 = add i64 %t393, %t399  ; past operand 2
  %t427 = getelementptr i8, ptr %a.data.424, i64 %t426
  call void @llvm.memcpy.p0.p0.i64(ptr %t427, ptr %a.data.387, i64 %t406, i1 false)
  %t428 = trunc i64 %t416 to i32
  %a1.first.addr.429 = getelementptr inbounds i32, ptr %a.bounds.423, i32 0
  store i32 %t411, ptr %a1.first.addr.429
  %a1.last.addr.430 = getelementptr inbounds i32, ptr %a.bounds.423, i32 1
  store i32 %t428, ptr %a1.last.addr.430
  %fat.data.431 = insertvalue {ptr, ptr} undef, ptr %a.data.424, 0
  %fat.432 = insertvalue {ptr, ptr} %fat.data.431, ptr %a.bounds.423, 1
  ret {ptr, ptr} %fat.432
L1110:
  br label %L1100
  ; -- END IF
L1100:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.308
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L1074

  ; -- ELSIF #3
  ; [sparrow-json.adb:879:13]
L1097:
  %t434 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t435 = getelementptr i8, ptr %t434, i64 69  ; field
  %t436 = load i8, ptr %t435  ; .Of_Shape
  store i1 true, ptr %t437
  %t439 = icmp eq i8 %t436, 0
  %t440 = xor i1 %t439, 1
  %t441 = load i1, ptr %t437
  %t442 = and i1 %t441, %t440
  store i1 %t442, ptr %t437
  %t443 = load i1, ptr %t437
  br i1 %t443, label %L1116, label %L1115  ; try the next choice while none has matched
L1116:
  %t445 = icmp eq i8 %t436, 4
  %t446 = xor i1 %t445, 1
  %t447 = load i1, ptr %t437
  %t448 = and i1 %t447, %t446
  store i1 %t448, ptr %t437
  %t449 = load i1, ptr %t437
  br i1 %t449, label %L1117, label %L1115  ; try the next choice while none has matched
L1117:
  %t451 = icmp eq i8 %t436, 5
  %t452 = xor i1 %t451, 1
  %t453 = load i1, ptr %t437
  %t454 = and i1 %t453, %t452
  store i1 %t454, ptr %t437
  br label %L1115
L1115:
  %t455 = load i1, ptr %t437
  %t456 = xor i1 %t455, 1
  %t457 = zext i1 %t456 to i8
  %t458 = icmp ne i8 %t457, 0
  br i1 %t458, label %L1118, label %L1119  ; ELSIF cond
L1118:
  ; [sparrow-json.adb:880:16]
  ; ASSIGN Size :=
  ; [sparrow-json.adb:880:25]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t459 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t460 = getelementptr i8, ptr %t459, i64 69  ; field
  %t461 = load i8, ptr %t460  ; .Of_Shape
  %t463 = icmp eq i8 %t461, 0
  %t464 = zext i1 %t463 to i8
  %t465 = icmp ne i8 %t464, 0
  br i1 %t465, label %L1121, label %L1122  ; IF expression condition
L1121:
  ; apply Value (function)
  %t468 = load i32, ptr %item_s12128, !range !7
  %t469 = call {ptr, ptr} @sparrow__json__value_s3969430348(ptr %this_s12122, i32 %t468)
  %a.bounds.470 = extractvalue {ptr, ptr} %t469, 1
  %a1.first.addr.471 = getelementptr inbounds i32, ptr %a.bounds.470, i32 0
  %a1.first.472 = load i32, ptr %a1.first.addr.471
  %a1.last.addr.473 = getelementptr inbounds i32, ptr %a.bounds.470, i32 1
  %a1.last.474 = load i32, ptr %a1.last.addr.473
  %t475 = sext i32 %a1.first.472 to i64
  %t476 = sext i32 %a1.last.474 to i64
  %t477 = sub i64 %t476, %t475
  %t478 = add i64 %t477, 1
  %t479 = icmp sgt i64 %t475, %t476
  %t480 = select i1 %t479, i64 0, i64 %t478
  %t481 = trunc i64 %t480 to i32
  br label %L1123
L1123:
  br label %L1120
L1122:
  ; apply Child_Count (function)
  %t483 = load i32, ptr %item_s12128, !range !7
  %t484 = call i32 @sparrow__json__child_count_s2242993069(ptr %this_s12122, i32 %t483)
  br label %L1124
L1124:
  br label %L1120
L1120:
  %t485 = phi i32 [ %t481, %L1123 ], [ %t484, %L1124 ]
  store i32 %t485, ptr %size_s12129  ; assignment
  ; [sparrow-json.adb:882:16]
  ; IF statement
  ; -- evaluate condition
  %t487 = load i32, ptr %size_s12129, !range !9
  %t488 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t489 = getelementptr i8, ptr %t488, i64 70  ; field
  %t490 = load i32, ptr %t489  ; .Shortest
  %t491 = icmp slt i32 %t487, %t490
  %t492 = zext i1 %t491 to i8
  %t493 = icmp ne i8 %t492, 0
  br label %Lorelse_check1128
Lorelse_check1128:
  br i1 %t493, label %Lorelse_done1127, label %Lorelse_right1126
Lorelse_right1126:
  %t494 = load i32, ptr %size_s12129, !range !9
  %t495 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t496 = getelementptr i8, ptr %t495, i64 74  ; field
  %t497 = load i32, ptr %t496  ; .Longest
  %t498 = icmp sgt i32 %t494, %t497
  %t499 = zext i1 %t498 to i8
  %t500 = icmp ne i8 %t499, 0
  br label %Lorelse_merge1129
Lorelse_merge1129:
  br label %Lorelse_done1127
Lorelse_done1127:
  %t501 = phi i1 [ true, %Lorelse_check1128 ], [ %t500, %Lorelse_merge1129 ]
  %t502 = zext i1 %t501 to i8
  %t503 = icmp ne i8 %t502, 0
  br i1 %t503, label %L1130, label %L1131  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1130:
  ; [sparrow-json.adb:883:19]
  ; RETURN from Problem
  %t504 = load {ptr, ptr}, ptr %path_s12127
  %t505 = getelementptr [2 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.506 = insertvalue {ptr, ptr} undef, ptr %t505, 0
  %fat.507 = insertvalue {ptr, ptr} %fat.data.506, ptr @.bnd31, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Bounds_Problem (function)
  %t508 = load ptr, ptr %checked__component_s12125  ; renamed address
  %t509 = call {ptr, ptr} @sparrow__json__bounds_problem_s2930843696(ptr %t508)
  %a.bounds.510 = extractvalue {ptr, ptr} %t509, 1
  %a1.first.addr.511 = getelementptr inbounds i32, ptr %a.bounds.510, i32 0
  %a1.first.512 = load i32, ptr %a1.first.addr.511
  %a1.last.addr.513 = getelementptr inbounds i32, ptr %a.bounds.510, i32 1
  %a1.last.514 = load i32, ptr %a1.last.addr.513
  %t517 = icmp sle i32 %a1.first.512, %a1.last.514
  %t518 = icmp slt i32 %a1.first.512, 1
  %t519 = icmp sgt i32 %a1.first.512, 2147483647
  %t520 = or i1 %t518, %t519  ; low bound outside index subtype
  %t521 = icmp slt i32 %a1.last.514, 1
  %t522 = icmp sgt i32 %a1.last.514, 2147483647
  %t523 = or i1 %t521, %t522  ; high bound outside index subtype
  %t524 = or i1 %t520, %t523
  %t525 = and i1 %t517, %t524  ; non-null dim bound outside index subtype
  br i1 %t525, label %L1132, label %L1133, !prof !0
L1132:
  br label %L1069  ; array bound outside target index subtype
L1133:
  %a.bounds.526 = extractvalue {ptr, ptr} %t504, 1
  %a1.first.addr.527 = getelementptr inbounds i32, ptr %a.bounds.526, i32 0
  %a1.first.528 = load i32, ptr %a1.first.addr.527
  %a1.last.addr.529 = getelementptr inbounds i32, ptr %a.bounds.526, i32 1
  %a1.last.530 = load i32, ptr %a1.last.addr.529
  %a.data.531 = extractvalue {ptr, ptr} %t504, 0
  %a.bounds.532 = extractvalue {ptr, ptr} %fat.507, 1
  %a1.first.addr.533 = getelementptr inbounds i32, ptr %a.bounds.532, i32 0
  %a1.first.534 = load i32, ptr %a1.first.addr.533
  %a1.last.addr.535 = getelementptr inbounds i32, ptr %a.bounds.532, i32 1
  %a1.last.536 = load i32, ptr %a1.last.addr.535
  %a.data.537 = extractvalue {ptr, ptr} %fat.507, 0
  %a.bounds.538 = extractvalue {ptr, ptr} %t509, 1
  %a1.first.addr.539 = getelementptr inbounds i32, ptr %a.bounds.538, i32 0
  %a1.first.540 = load i32, ptr %a1.first.addr.539
  %a1.last.addr.541 = getelementptr inbounds i32, ptr %a.bounds.538, i32 1
  %a1.last.542 = load i32, ptr %a1.last.addr.541
  %a.data.543 = extractvalue {ptr, ptr} %t509, 0
  %t544 = sext i32 %a1.first.528 to i64
  %t545 = sext i32 %a1.last.530 to i64
  %t546 = sub i64 %t545, %t544
  %t547 = add i64 %t546, 1
  %t548 = icmp sgt i64 %t544, %t545
  %t549 = select i1 %t548, i64 0, i64 %t547
  %t550 = sext i32 %a1.first.534 to i64
  %t551 = sext i32 %a1.last.536 to i64
  %t552 = sub i64 %t551, %t550
  %t553 = add i64 %t552, 1
  %t554 = icmp sgt i64 %t550, %t551
  %t555 = select i1 %t554, i64 0, i64 %t553
  %t556 = add i64 %t549, %t555
  %t557 = sext i32 %a1.first.540 to i64
  %t558 = sext i32 %a1.last.542 to i64
  %t559 = sub i64 %t558, %t557
  %t560 = add i64 %t559, 1
  %t561 = icmp sgt i64 %t557, %t558
  %t562 = select i1 %t561, i64 0, i64 %t560
  %t563 = add i64 %t556, %t562
  %t564 = icmp eq i64 %t549, 0
  %t565 = select i1 %t564, i32 %a1.first.534, i32 %a1.first.528  ; result low (null-left → right's low)
  %t566 = icmp eq i64 %t556, 0
  %t567 = select i1 %t566, i32 %a1.first.540, i32 %t565  ; result low (null-left → right's low)
  %t568 = sext i32 %t567 to i64
  %t569 = add i64 %t568, %t563
  %t570 = sub i64 %t569, 1  ; low + total_len - 1
  %t571 = sext i32 %a1.last.542 to i64
  %t572 = select i1 %t566, i64 %t571, i64 %t570  ; result high (null-left → right's high)
  %t573 = icmp ne i64 %t563, 0
  %t575 = sext i32 2147483647 to i64
  %t576 = icmp sgt i64 %t572, %t575
  %t577 = and i1 %t576, %t573  ; upper-bound check (non-null result)
  br i1 %t577, label %L1134, label %L1135, !prof !0
L1134:
  br label %L1069  ; catenation result upper bound exceeds index subtype
L1135:
  %a.block.bytes.578 = add i64 %t563, 8  ; bounds and elements together
  %a.bounds.579 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.578)
  %a.data.580 = getelementptr i8, ptr %a.bounds.579, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.580, ptr %a.data.531, i64 %t549, i1 false)
  %t581 = getelementptr i8, ptr %a.data.580, i64 %t549
  call void @llvm.memcpy.p0.p0.i64(ptr %t581, ptr %a.data.537, i64 %t555, i1 false)
  %t582 = add i64 %t549, %t555  ; past operand 2
  %t583 = getelementptr i8, ptr %a.data.580, i64 %t582
  call void @llvm.memcpy.p0.p0.i64(ptr %t583, ptr %a.data.543, i64 %t562, i1 false)
  %t584 = trunc i64 %t572 to i32
  %a1.first.addr.585 = getelementptr inbounds i32, ptr %a.bounds.579, i32 0
  store i32 %t567, ptr %a1.first.addr.585
  %a1.last.addr.586 = getelementptr inbounds i32, ptr %a.bounds.579, i32 1
  store i32 %t584, ptr %a1.last.addr.586
  %fat.data.587 = insertvalue {ptr, ptr} undef, ptr %a.data.580, 0
  %fat.588 = insertvalue {ptr, ptr} %fat.data.587, ptr %a.bounds.579, 1
  ret {ptr, ptr} %fat.588
L1131:
  br label %L1125
  ; -- END IF
L1125:
  br label %L1074
L1119:
  br label %L1074
  ; -- END IF
L1074:
  %ss.mark.held.589 = load { ptr, i64, i64 }, ptr %ss.mark.55
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.589)  ; secondary stack master left
  %ss.mark.held.590 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.590)  ; secondary stack master left
  br label %L1065
L1065:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  %t591 = icmp eq i64 %t51, %Checked.last
  br i1 %t591, label %L1066, label %L1136  ; -> loop.exit / loop.inc
L1136:
  %t592 = add nsw i64 %t51, 1
  store i64 %t592, ptr %t33
  br label %L1064
L1066:
  ; [sparrow-json.adb:888:7]
  ; RETURN from Problem
  %t593 = getelementptr [0 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.594 = insertvalue {ptr, ptr} undef, ptr %t593, 0
  %fat.595 = insertvalue {ptr, ptr} %fat.data.594, ptr @.bnd32, 1
  %a.data.596 = extractvalue {ptr, ptr} %fat.595, 0
  %a.bounds.597 = extractvalue {ptr, ptr} %fat.595, 1
  %a1.first.addr.598 = getelementptr inbounds i32, ptr %a.bounds.597, i32 0
  %a1.first.599 = load i32, ptr %a1.first.addr.598
  %a1.last.addr.600 = getelementptr inbounds i32, ptr %a.bounds.597, i32 1
  %a1.last.601 = load i32, ptr %a1.last.addr.600
  %t602 = sext i32 %a1.first.599 to i64
  %t603 = sext i32 %a1.last.601 to i64
  %t604 = sub i64 %t603, %t602
  %t605 = add i64 %t604, 1
  %t606 = icmp sgt i64 %t602, %t603
  %t607 = select i1 %t606, i64 0, i64 %t605
  %t608 = mul i64 %t607, 1
  %a.block.bytes.609 = add i64 %t608, 8  ; bounds and elements together
  %a.bounds.610 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.609)
  %a.data.611 = getelementptr i8, ptr %a.bounds.610, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.610, ptr %a.bounds.597, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.611, ptr %a.data.596, i64 %t608, i1 false)
  %fat.data.612 = insertvalue {ptr, ptr} undef, ptr %a.data.611, 0
  %fat.613 = insertvalue {ptr, ptr} %fat.data.612, ptr %a.bounds.610, 1
  ret {ptr, ptr} %fat.613
}


; Package body elaboration
define void @sparrow__json___elab() nounwind uwtable {
entry:
  ; elaborate Default_Options
  %t6 = getelementptr i8, ptr @sparrow__json__default_options, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  store i8 0, ptr %t7
  store i1 true, ptr @sparrow__json__is_valid_s2705485922.elab  ; Is_Valid body elaborated
  store i1 true, ptr @sparrow__json__initialize_s3745807643.elab  ; Initialize body elaborated
  store i1 true, ptr @sparrow__json__finalize_s3745807643.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__json__parse_s2921517333.elab  ; Parse body elaborated
  store i1 true, ptr @sparrow__json__kind_of_s2843593631.elab  ; Kind_Of body elaborated
  store i1 true, ptr @sparrow__json__value_s3969430348.elab  ; Value body elaborated
  store i1 true, ptr @sparrow__json__name_s3969430348.elab  ; Name body elaborated
  store i1 true, ptr @sparrow__json__boolean_value_s3676453575.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__json__get_integer_s2198352556.elab  ; Get_Integer body elaborated
  store i1 true, ptr @sparrow__json__convert_s3439442562.elab  ; Convert body elaborated
  store i1 true, ptr @sparrow__json__get_float_s3279158819.elab  ; Get_Float body elaborated
  store i1 true, ptr @sparrow__json__first_child_s3434965801.elab  ; First_Child body elaborated
  store i1 true, ptr @sparrow__json__next_sibling_s3434965801.elab  ; Next_Sibling body elaborated
  store i1 true, ptr @sparrow__json__child_count_s2242993069.elab  ; Child_Count body elaborated
  store i1 true, ptr @sparrow__json__member_s4135874505.elab  ; Member body elaborated
  store i1 true, ptr @sparrow__json__element_s3866508850.elab  ; Element body elaborated
  store i1 true, ptr @sparrow__json__find_s2785186249.elab  ; Find body elaborated
  store i1 true, ptr @sparrow__json__text_s4063376488.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__json__integer_value_s3733771962.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__json__float_value_s3842019328.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__json__boolean_value_s3642084594.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__json__length_s2492444813.elab  ; Length body elaborated
  store i1 true, ptr @sparrow__json__required_s2395580118.elab  ; Required body elaborated
  store i1 true, ptr @sparrow__json__optional_s2395580118.elab  ; Optional body elaborated
  store i1 true, ptr @sparrow__json__problem_s3900233084.elab  ; Problem body elaborated
  store i1 true, ptr @sparrow__json.elab  ; Json body elaborated
  ret void
}


; String constants
@sparrow__json.elab = linkonce_odr global i1 false
@sparrow__json__parse_s2921517333.elab = linkonce_odr global i1 false
@sparrow__json__is_valid_s2705485922.elab = linkonce_odr global i1 false
@sparrow__json__kind_of_s2843593631.elab = linkonce_odr global i1 false
@sparrow__json__member_s4135874505.elab = linkonce_odr global i1 false
@sparrow__json__first_child_s3434965801.elab = linkonce_odr global i1 false
@sparrow__json__next_sibling_s3434965801.elab = linkonce_odr global i1 false
@sparrow__json__child_count_s2242993069.elab = linkonce_odr global i1 false
@sparrow__json__name_s3969430348.elab = linkonce_odr global i1 false
@sparrow__json__value_s3969430348.elab = linkonce_odr global i1 false
@sparrow__json__boolean_value_s3676453575.elab = linkonce_odr global i1 false
@sparrow__json__get_integer_s2198352556.elab = linkonce_odr global i1 false
@sparrow__json__get_float_s3279158819.elab = linkonce_odr global i1 false
@sparrow__json__find_s2785186249.elab = linkonce_odr global i1 false
@sparrow__json__has_s3925802151.elab = linkonce_odr global i1 false
@sparrow__json__element_s3866508850.elab = linkonce_odr global i1 false
@sparrow__json__text_s4063376488.elab = linkonce_odr global i1 false
@sparrow__json__integer_value_s3733771962.elab = linkonce_odr global i1 false
@sparrow__json__float_value_s3842019328.elab = linkonce_odr global i1 false
@sparrow__json__boolean_value_s3642084594.elab = linkonce_odr global i1 false
@sparrow__json__length_s2492444813.elab = linkonce_odr global i1 false
@sparrow__json__required_s2395580118.elab = linkonce_odr global i1 false
@sparrow__json__optional_s2395580118.elab = linkonce_odr global i1 false
@sparrow__json__problem_s3900233084.elab = linkonce_odr global i1 false
@sparrow__json__initialize_s3745807643.elab = linkonce_odr global i1 false
@sparrow__json__finalize_s3745807643.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__json__node_array_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__json__node_array_access
@at_end_s11956.elab = linkonce_odr global i1 false
@current_s11957.elab = linkonce_odr global i1 false
@sizes_hold_s11958.elab = linkonce_odr global i1 false
@expect_s11959.elab = linkonce_odr global i1 false
@skip_whitespace_s11961.elab = linkonce_odr global i1 false
@put_s11962.elab = linkonce_odr global i1 false
@put_utf8_s11965.elab = linkonce_odr global i1 false
@hex_quad_s11969.elab = linkonce_odr global i1 false
@unicode_escape_s11973.elab = linkonce_odr global i1 false
@parse_string_s11976.elab = linkonce_odr global i1 false
@new_node_s11980.elab = linkonce_odr global i1 false
@parse_literal_s11983.elab = linkonce_odr global i1 false
@parse_number_s11987.elab = linkonce_odr global i1 false
@parse_value_s11992.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [4 x i8] c"true", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [5 x i8] c"false", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [4 x i8] c"null", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@take_s11990.elab = linkonce_odr global i1 false
@digits_run_s11991.elab = linkonce_odr global i1 false
@continuation_s11967.elab = linkonce_odr global i1 false
@sparrow__json__exists_s3676453575.elab = linkonce_odr global i1 false
@sparrow__json__text_of_s2728905490.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__json__convert_s3439442562.elab = linkonce_odr global i1 false
@sparrow__json__step_s4135874505.elab = linkonce_odr global i1 false
@sparrow__json__make_rule_s3764636875.elab = linkonce_odr global i1 false
@sparrow__json__shape_name_s2789376225.elab = linkonce_odr global i1 false
@.str7 = private unnamed_addr constant [4 x i8] c"text", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [8 x i8] c"a number", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [10 x i8] c"an integer", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [13 x i8] c"true or false", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [8 x i8] c"an array", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [9 x i8] c"an object", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [7 x i8] c"a value", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@sparrow__json__fits_s2366767181.elab = linkonce_odr global i1 false
@sparrow__json__image_s4000210170.elab = linkonce_odr global i1 false
@sparrow__json__range_problem_s2930843696.elab = linkonce_odr global i1 false
@.str14 = private unnamed_addr constant [17 x i8] c"must be at least ", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [16 x i8] c"must be at most ", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [13 x i8] c"must be from ", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [4 x i8] c" to ", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__json__bounds_problem_s2930843696.elab = linkonce_odr global i1 false
@.str18 = private unnamed_addr constant [5 x i8] c" byte", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [8 x i8] c" element", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [7 x i8] c" member", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@units_s12120.elab = linkonce_odr global i1 false
@.str21 = private unnamed_addr constant [19 x i8] c"must have at least ", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [18 x i8] c"must have at most ", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [10 x i8] c"must have ", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [4 x i8] c" to ", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [1 x i8] c"s", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [30 x i8] c"the body must be a JSON object", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [10 x i8] c": required", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [10 x i8] c": must be ", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims


; Spec-only package elaboration
define linkonce_odr void @ada___elab() nounwind uwtable {
entry:
  ret void
}

  ; [system.ads:4:1]
  ; CONST MIN_INT : i32
  ; [system.ads:4:28]
  ; CONST MAX_INT : i32
  ; [system.ads:5:1]
  ; CONST MAX_DIGITS : i32
  ; [system.ads:5:25]
  ; CONST MAX_MANTISSA : i32
  ; [system.ads:6:1]
  ; CONST FINE_DELTA : double
  ; [system.ads:6:33]
  ; CONST TICK : double
  ; [system.ads:7:1]
  ; CONST STORAGE_UNIT : i32
  ; [system.ads:7:26]
  ; CONST MEMORY_SIZE : i32
  ; [system.ads:8:1]
  ; CONST SYSTEM_NAME : i8
@system__system_name = linkonce_odr global i8 0
  ; [system.ads:10:1]
  ; [system.ads:11:1]
  ; CONST C_LONG_BITS : i32
  ; [system.ads:14:1]
  ; CONST NULL_ADDRESS : i64
; Spec-only package elaboration
define linkonce_odr void @system___elab() nounwind uwtable {
entry:
  ; elaborate SYSTEM_NAME
  store i8 0, ptr @system__system_name
  ret void
}

; Protected type: Exclusive_Lock

; ============================================================
; FUNCTION Cursors_Prohibited
  ; [turboada-runtime-legacy.ada:2563:5]
; ============================================================
; FUNCTION Elements_Prohibited
  ; [turboada-runtime-legacy.ada:2564:5]
; Protected object: Serials
@ada__containers__balanced_trees__serials = linkonce_odr global [56 x i8] zeroinitializer, align 8  ; protected object
; Protected type: Object_Lock

; ============================================================
; FUNCTION New_Lock
  ; [turboada-runtime-legacy.ada:2595:5]
; ============================================================
; FUNCTION Lower
  ; [turboada-runtime-legacy.ada:4768:3]
; ============================================================
; FUNCTION Upper
  ; [turboada-runtime-legacy.ada:4770:3]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4781:5]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4786:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4790:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4794:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4798:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4802:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4807:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4880:5]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4885:5]
; ============================================================
; PROCEDURE Check_Cursors
  ; [turboada-runtime-legacy.ada:4890:5]
; ============================================================
; PROCEDURE Check_Elements
  ; [turboada-runtime-legacy.ada:4891:5]
; Protected body: Serials

; ============================================================
; PROCEDURE Next
  ; [turboada-runtime-legacy.ada:4893:7]
; ============================================================
; FUNCTION Fresh_Serial
  ; [turboada-runtime-legacy.ada:4895:5]
; ============================================================
; PROCEDURE Admit
  ; [turboada-runtime-legacy.ada:4899:7]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4900:7]
; ============================================================
; PROCEDURE Take
  ; [turboada-runtime-legacy.ada:4905:5]
; ============================================================
; PROCEDURE Drop
  ; [turboada-runtime-legacy.ada:4911:5]
; Package body elaboration
define linkonce_odr void @ada__containers__balanced_trees___elab() nounwind uwtable {
entry:
  store i1 true, ptr @ada__containers__balanced_trees__initialize_s2860078277.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__finalize_s2860078277.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_cursors_s4070302389.elab  ; Check_Cursors body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_elements_s4070302389.elab  ; Check_Elements body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__serials__next_s2701081346.elab  ; Next body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__fresh_serial_s2162345698.elab  ; Fresh_Serial body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__admit_s3825267641.elab  ; Admit body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__release_s4196202084.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__guards.elab  ; Guards body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__indefinite.elab  ; Indefinite body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__trees.elab  ; Trees body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__tables.elab  ; Tables body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__maps.elab  ; Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__sets.elab  ; Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_maps.elab  ; Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_sets.elab  ; Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees.elab  ; Balanced_Trees body elaborated
  ret void
}


; Package body elaboration
define linkonce_odr void @ada__containers___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1532, label %L1531, !prof !1  ; stack extent probe
L1531:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1532
L1532:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1534, label %L1533, !prof !1
L1533:
  br label %L1535
L1535:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1534:
  %t13 = getelementptr i8, ptr %t5, i64 48  ; Count default
  store i32 %t6, ptr %t13
  store i1 true, ptr @ada__containers__exclusive_lock__release_s3825267641.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__initialize_s2835775280.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s2835775280.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s4129986124.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s4129986124.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s3476503371.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s3476503371.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__generic_sort.elab  ; Generic_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_array_sort.elab  ; Generic_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_constrained_array_sort.elab  ; Generic_Constrained_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__direct_storage.elab  ; Direct_Storage body elaborated
  store i1 true, ptr @ada__containers__indirect_storage.elab  ; Indirect_Storage body elaborated
  call void @ada__containers__balanced_trees___elab()  ; nested package body
  store i1 true, ptr @ada__containers__bounded_hashed_maps.elab  ; Bounded_Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__bounded_hashed_sets.elab  ; Bounded_Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__vector_core.elab  ; Vector_Core body elaborated
  store i1 true, ptr @ada__containers__list_core.elab  ; List_Core body elaborated
  store i1 true, ptr @ada__containers__holder_core.elab  ; Holder_Core body elaborated
  store i1 true, ptr @ada__containers.elab  ; Containers body elaborated
  ret void
}


; String constants
@ada__containers.elab = linkonce_odr global i1 false
@ada__containers__exclusive_lock__release_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__generic_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_constrained_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_sort.elab = linkonce_odr global i1 false
@ada__containers__direct_storage.elab = linkonce_odr global i1 false
@ada__containers__indirect_storage.elab = linkonce_odr global i1 false
@ada__containers__vector_core.elab = linkonce_odr global i1 false
@ada__containers__list_core.elab = linkonce_odr global i1 false
@ada__containers__holder_core.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__initialize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__finalize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_cursors_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_elements_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__serials__next_s2701081346.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__fresh_serial_s2162345698.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__admit_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__release_s4196202084.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__guards.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__indefinite.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__trees.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__tables.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__sets.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__initialize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__finalize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__initialize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__finalize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__initialize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__finalize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees.elab = linkonce_odr global i1 false
!7 = !{i32 0, i32 1048577}
!8 = !{i8 0, i8 2}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i8 0, i8 7}
!12 = !{i32 0, i32 1114112}
!13 = !{i8 0, i8 3}
