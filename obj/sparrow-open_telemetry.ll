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
declare ptr @aligned_alloc (i64, i64)
declare i32 @printf (ptr, ...)
declare i32 @snprintf (ptr noalias nocapture writeonly, i64, ptr nocapture readonly, ...)
declare i64 @strlen (ptr nocapture)
declare double @strtod (ptr readonly, ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i64 @pthread_self ()
declare i32 @pthread_setname_np (i64, ptr)
declare i64 @syscall (i64, ...)
declare i64 @sysconf (i32)
declare i32 @getrlimit (i32, ptr)
declare i32 @nanosleep (ptr, ptr)
declare i32 @sched_yield ()
declare i32 @clock_gettime (i32, ptr)
declare i32 @pthread_create (ptr, ptr, ptr, ptr)
declare i32 @pthread_attr_init (ptr)
declare i32 @pthread_attr_setstacksize (ptr, i64)
declare i32 @pthread_attr_destroy (ptr)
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
declare i64 @llvm.fptosi.sat.i64.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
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
; a Finalize that propagated leaves its mark here; the finalization
; that invoked it carries on, and turns the mark into PROGRAM_ERROR
; once every object it owes has been finalized
@__finalize_failed = linkonce_odr thread_local(initialexec) global i8 0
@__master_chain = linkonce_odr thread_local(initialexec) global ptr null
; retired master records, reusable by this thread; enter and release
; both run on the owning task's thread, so no lock guards this list
@__master_free = linkonce_odr thread_local(initialexec) global ptr null
; retired task control blocks, reusable by this thread; created and
; reclaimed by the master's owner, so no lock guards this list either
@__tcb_free = linkonce_odr thread_local(initialexec) global ptr null
@__self_task = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
; a task's STORAGE_SIZE is its thread's stack, asked for exactly.
; Zero asks for the host's own default; a size the host refuses --
; one below its own floor -- leaves that default standing, since a
; stack larger than the one asked for is always sound, and nothing
; here invents a floor of its own
define linkonce_odr i32 @__ada_rt_thread_spawn(ptr %slot, ptr %arg, i64 %stack) {
entry:
  %attr = alloca [64 x i8], align 16  ; the largest host pthread_attr_t (macOS: 64)
  %sized = icmp ne i64 %stack, 0
  br i1 %sized, label %ask, label %spawn
ask:
  %_i = call i32 @pthread_attr_init(ptr %attr)
  %_s = call i32 @pthread_attr_setstacksize(ptr %attr, i64 %stack)
  br label %spawn
spawn:
  %use = phi ptr [ null, %entry ], [ %attr, %ask ]
  %rc = call i32 @pthread_create(ptr %slot, ptr %use, ptr @__ada_task_wrapper, ptr %arg)
  br i1 %sized, label %drop, label %done
drop:
  %_d = call i32 @pthread_attr_destroy(ptr %attr)
  br label %done
done:
  ret i32 %rc
}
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
define linkonce_odr void @__ada_rt_sleep_us(i64 %us) {
entry:
  %ts = alloca [16 x i8], align 8
  %sec = sdiv i64 %us, 1000000
  %rem = srem i64 %us, 1000000
  %ns = mul i64 %rem, 1000
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  store i64 %sec, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  store i64 %ns, ptr %nsp
  br label %loop
loop:
  %r = call i32 @nanosleep(ptr %ts, ptr %ts)
  %interrupted = icmp ne i32 %r, 0
  br i1 %interrupted, label %loop, label %done
done:
  ret void
}
define linkonce_odr void @__ada_rt_yield() {
  %_y = call i32 @sched_yield()
  ret void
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
@__exc.abort            = linkonce_odr constant [6 x i8] c"ABORT\00"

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

; A collection a pool cannot serve -- an unconstrained array, a
; discriminated record, an object above the block cutoff -- is one
; malloc per object, so it is counted per object too: beside a malloc
; the count is free, and the reservation is the one a pool grows
; against, so the two routes cannot disagree about the collection.
define linkonce_odr noalias ptr @__ada_collection_allocate(ptr %pool, i64 %size) uwtable {
entry:
  %lock.take = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.take = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.take = icmp ne i8 %shared.take, 0
  br i1 %guarded.take, label %spin.take, label %held.take
spin.take:
  %was.take = atomicrmw xchg ptr %lock.take, i32 1 acquire, align 4
  %busy.take = icmp ne i32 %was.take, 0
  br i1 %busy.take, label %spin.take, label %held.take
held.take:
  %spare = call i64 @__ada_collection_spare(ptr %pool)
  %over = icmp ugt i64 %size, %spare
  br i1 %over, label %refuse, label %charge
charge:
  call void @__ada_collection_adjust(ptr %pool, i64 %size)
  br i1 %guarded.take, label %unlock.charge, label %obtain
unlock.charge:
  store atomic i32 0, ptr %lock.take release, align 4
  br label %obtain
obtain:
  %p = call ptr @malloc (i64 %size)
  %isnull = icmp eq ptr %p, null
  br i1 %isnull, label %refund, label %ok
ok:
  ret ptr %p
refuse:
  br i1 %guarded.take, label %unlock.refuse, label %refused
unlock.refuse:
  store atomic i32 0, ptr %lock.take release, align 4
  br label %refused
refused:
  br label %raise
refund:
  %back = sub i64 0, %size
  %lock.give = getelementptr inbounds i8, ptr %pool, i64 544
  %shared.give = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.give = icmp ne i8 %shared.give, 0
  br i1 %guarded.give, label %spin.give, label %held.give
spin.give:
  %was.give = atomicrmw xchg ptr %lock.give, i32 1 acquire, align 4
  %busy.give = icmp ne i32 %was.give, 0
  br i1 %busy.give, label %spin.give, label %held.give
held.give:
  call void @__ada_collection_adjust(ptr %pool, i64 %back)
  br i1 %guarded.give, label %unlock.give, label %raise
unlock.give:
  store atomic i32 0, ptr %lock.give release, align 4
  br label %raise
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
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

; a task's secondary stack dies with the task: the body has returned,
; so no frame of it is left to hold a pointer into a chunk, and no
; other task can -- the four words are thread-local.  The head is
; cleared first, so a thread the host hands back starts empty.
define linkonce_odr void @__ada_sec_stack_drop() nounwind {
entry:
  %head = load ptr, ptr @__ss_first
  store ptr null, ptr @__ss_first
  store ptr null, ptr @__ss_chunk
  store i64 0, ptr @__ss_top
  store i64 0, ptr @__ss_limit
  br label %walk
walk:
  %chunk = phi ptr [ %head, %entry ], [ %next, %drop ]
  %spent = icmp eq ptr %chunk, null
  br i1 %spent, label %out, label %drop
drop:
  %next = load ptr, ptr %chunk  ; the link, before the chunk goes
  call void @free (ptr %chunk)
  br label %walk
out:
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

define linkonce_odr void @__ada_rv_init(ptr %rv, ptr %task, i64 %entry_idx, ptr %params) nounwind {
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  store ptr %task, ptr %tp
  %ip = getelementptr i8, ptr %rv, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  store i64 %entry_idx, ptr %ip
  %pp = getelementptr i8, ptr %rv, i64 16  ; Rendezvous_Record.PARAMETER_BLOCK
  store ptr %params, ptr %pp
  %cfp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  store i32 0, ptr %cfp
  %wpp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store i32 0, ptr %wpp
  %nxp = getelementptr i8, ptr %rv, i64 32  ; Rendezvous_Record.NEXT
  store ptr null, ptr %nxp
  %exp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 0, ptr %exp
  %emp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr null, ptr %emp
; a call starts on the server it names, may be withdrawn while it is
;   queued, and has no deadline until its caller gives it one
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 9223372036854775807, ptr %dlp
  %callerp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = call ptr @__ada_self()
  store ptr %caller, ptr %callerp
  %tkp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store i8 0, ptr %tkp
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  store i8 1, ptr %canp
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  store i8 0, ptr %rqp
  ret void
}

; every wait in the runtime is given an absolute deadline in the
; microseconds of __ada_rt_now_us, 9223372036854775807 for none; this
; is the one place a relative delay becomes one
define linkonce_odr i64 @__ada_deadline(i64 %us) nounwind {
  %now = call i64 @__ada_rt_now_us()
  %at = add i64 %now, %us
  ret i64 %at
}

; a call joins its queue at the tail, in arrival order, under the lock
; of whatever owns the queue -- a task's, or a protected object's
define linkonce_odr void @__ada_queue_append(ptr %qhp, ptr %rv) {
entry:
  br label %walk
walk:
  %linkp = phi ptr [ %qhp, %entry ], [ %nxp, %adv ]
  %cur = load ptr, ptr %linkp
  %tail = icmp eq ptr %cur, null
  br i1 %tail, label %append, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  br label %walk
append:
  store atomic ptr %rv, ptr %linkp seq_cst, align 8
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

; ---- Exception occurrences: the message of the current one, the
;      unhandled report's layout, and Ada.Exceptions over the copies
;      an Exception_Occurrence holds ----
@__exception_message = linkonce_odr thread_local(initialexec) global [201 x i8] zeroinitializer
@.occurrence.bare = linkonce_odr constant [6 x i8] c"%s%s\0A\00", align 2
@.occurrence.inline = linkonce_odr constant [13 x i8] c"%s%s : %.*s\0A\00", align 2
@.occurrence.block = linkonce_odr constant [10 x i8] c"%s%s\0A%.*s\00", align 2
@.occurrence.unhandled = linkonce_odr constant [22 x i8] c"Unhandled exception: \00", align 2
@.occurrence.raised = linkonce_odr constant [8 x i8] c"raised \00", align 2
@.detail.message_null_occurrence = linkonce_odr constant [66 x i8] c"Exception_Message was given an occurrence that holds no exception\00", align 2
@.detail.information_null_occurrence = linkonce_odr constant [70 x i8] c"Exception_Information was given an occurrence that holds no exception\00", align 2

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

define linkonce_odr void @__ada_pend_text(ptr %text, i64 %length) nounwind {
entry:
  %empty = icmp slt i64 %length, 1
  br i1 %empty, label %none, label %some
none:
  store ptr null, ptr @__pending_detail
  ret void
some:
  %long = icmp sgt i64 %length, 200
  %kept = select i1 %long, i64 200, i64 %length
  call void @llvm.memmove.p0.p0.i64(ptr @__exception_message, ptr %text, i64 %kept, i1 false)
  %end = getelementptr i8, ptr @__exception_message, i64 %kept
  store i8 0, ptr %end
  store ptr @__exception_message, ptr @__pending_detail
  ret void
}

define linkonce_odr void @__ada_occurrence_capture(ptr %x) nounwind {
entry:
  %current = load ptr, ptr @__current_exception
  %identity = ptrtoint ptr %current to i64
  store i64 %identity, ptr %x, align 1
  %detail_at = getelementptr i8, ptr %x, i64 8
  %length_at = getelementptr i8, ptr %x, i64 16
  %text_at = getelementptr i8, ptr %x, i64 20
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %held, label %kept
kept:
  %detail_word = ptrtoint ptr %detail to i64
  store i64 %detail_word, ptr %detail_at, align 1
  store i32 0, ptr %length_at, align 1
  ret void
held:
  %length = call i64 @strlen(ptr %detail)
  call void @llvm.memcpy.p0.p0.i64(ptr %text_at, ptr %detail, i64 %length, i1 false)
  store i64 0, ptr %detail_at, align 1
  %length32 = trunc i64 %length to i32
  store i32 %length32, ptr %length_at, align 1
  ret void
}

define linkonce_odr ptr @__ada_occurrence_text(ptr %x, ptr %length_out) nounwind {
entry:
  %detail_at = getelementptr i8, ptr %x, i64 8
  %detail_word = load i64, ptr %detail_at, align 1
  %kept = icmp ne i64 %detail_word, 0
  br i1 %kept, label %shared, label %held
shared:
  %detail = inttoptr i64 %detail_word to ptr
  %detail_length = call i64 @strlen(ptr %detail)
  store i64 %detail_length, ptr %length_out
  ret ptr %detail
held:
  %length_at = getelementptr i8, ptr %x, i64 16
  %held_length32 = load i32, ptr %length_at, align 1
  %held_length = sext i32 %held_length32 to i64
  store i64 %held_length, ptr %length_out
  %text_at = getelementptr i8, ptr %x, i64 20
  ret ptr %text_at
}

define linkonce_odr ptr @__ada_message_export() nounwind {
entry:
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %copy, label %shared
shared:
  ret ptr %detail
copy:
  %length = call i64 @strlen(ptr %detail)
  %room = add i64 %length, 1
  %block = call ptr @malloc(i64 %room)
  %lost = icmp eq ptr %block, null
  br i1 %lost, label %none, label %fill
none:
  ret ptr null
fill:
  call void @llvm.memcpy.p0.p0.i64(ptr %block, ptr %detail, i64 %room, i1 false)
  %address = ptrtoint ptr %block to i64
  %marked = or i64 %address, 1
  %handle = inttoptr i64 %marked to ptr
  ret ptr %handle
}

define linkonce_odr void @__ada_message_import(ptr %handle) nounwind {
entry:
  %address = ptrtoint ptr %handle to i64
  %mark = and i64 %address, 1
  %copied = icmp ne i64 %mark, 0
  br i1 %copied, label %adopt, label %share
share:
  store ptr %handle, ptr @__pending_detail
  ret void
adopt:
  %cleared = and i64 %address, -2
  %block = inttoptr i64 %cleared to ptr
  %length = call i64 @strlen(ptr %block)
  call void @__ada_pend_text(ptr %block, i64 %length)
  call void @free(ptr %block)
  ret void
}

define linkonce_odr {ptr, ptr} @__ada_exception_message(ptr %x) uwtable {
entry:
  %length_slot = alloca i64, align 8
  %id = load i64, ptr %x, align 1
  %null = icmp eq i64 %id, 0
  br i1 %null, label %refuse, label %live
refuse:
  store ptr @.detail.message_null_occurrence, ptr @__pending_detail
  %refused = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %refused)
  unreachable
live:
  %data = call ptr @__ada_occurrence_text(ptr %x, ptr %length_slot)
  %length = load i64, ptr %length_slot
  %length_bt = trunc i64 %length to i32
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %length_bt, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %data, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

define linkonce_odr {ptr, ptr} @__ada_exception_information(ptr %x) uwtable {
entry:
  %length_slot = alloca i64, align 8
  %id = load i64, ptr %x, align 1
  %null = icmp eq i64 %id, 0
  br i1 %null, label %refuse, label %live
refuse:
  store ptr @.detail.information_null_occurrence, ptr @__pending_detail
  %refused = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %refused)
  unreachable
live:
  %name = inttoptr i64 %id to ptr
  %data = call ptr @__ada_occurrence_text(ptr %x, ptr %length_slot)
  %length = load i64, ptr %length_slot
  %format = call ptr @__ada_occurrence_format(ptr %data, i64 %length)
  %name_length = call i64 @strlen(ptr %name)
  %text_room = add i64 %name_length, %length
  %room = add i64 %text_room, 16
  %buffer = call ptr @__ada_sec_stack_alloc(i64 %room)
  %precision = trunc i64 %length to i32
  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buffer, i64 %room, ptr %format, ptr @.occurrence.raised, ptr %name, i32 %precision, ptr %data)
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %written, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %buffer, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

; Tasking runtime
; RM 9.10: a delay statement is a point an abnormal task completes at,
; so a task parks on its own word to the deadline and its aborter's
; signal ends the wait; the environment task, which nothing can
; abort, keeps the bare sleep
define linkonce_odr void @__ada_delay(i64 %deadline) {
entry:
  %self = load ptr, ptr @__self_task
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %sleep, label %abortable
sleep:
  %now = call i64 @__ada_rt_now_us()
  %left = sub i64 %deadline, %now
  %pos = icmp sgt i64 %left, 0
  br i1 %pos, label %nap, label %done
nap:
  call void @__ada_rt_sleep_us(i64 %left)
  br label %done
abortable:
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  br label %wloop
wloop:
  %seq = call i32 @__ada_task_wake_seq(ptr %self)
  %ap = load atomic i8, ptr %apf monotonic, align 1
  %abandoned = icmp ne i8 %ap, 0
  br i1 %abandoned, label %done, label %park
park:
  %expired = call i32 @__ada_task_park(ptr %self, i32 %seq, i32 0, i64 %deadline)
  %over = icmp ne i32 %expired, 0
  br i1 %over, label %done, label %wloop
done:
  ret void
}

; an aborter reads the queue before the record, and this writes them
; the other way about, so a record it reads is one whose queue it has
; already read -- and a record is only ever dereferenced after the
; unlink below finds it still queued, which is to say still alive
define linkonce_odr void @__ada_set_pending_rendezvous(ptr %self, ptr %rv, ptr %task, i8 %protected) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %done, label %record
record:
  %prvp = getelementptr i8, ptr %self, i64 72  ; Task_Control_Block.PENDING_RENDEZVOUS
  %ptp = getelementptr i8, ptr %self, i64 136  ; Task_Control_Block.PENDING_TARGET
  %dropping = icmp eq ptr %rv, null
  br i1 %dropping, label %clear, label %fill
fill:
  %pkp = getelementptr i8, ptr %self, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  store atomic i8 %protected, ptr %pkp seq_cst, align 1
  store atomic ptr %task, ptr %ptp seq_cst, align 8
  store atomic ptr %rv, ptr %prvp seq_cst, align 8
  br label %done
clear:
  store atomic ptr null, ptr %prvp seq_cst, align 8
  store atomic ptr null, ptr %ptp seq_cst, align 8
  br label %done
done:
  ret void
}

define linkonce_odr i32 @__ada_task_wake_seq(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %seq = load atomic i32, ptr %wp acquire, align 4
  ret i32 %seq
}

define linkonce_odr void @__ada_task_signal(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %_bump = atomicrmw add ptr %wp, i32 1 seq_cst
  call void @__ada_wake_word(ptr %wp, ptr %pp)
  ret void
}

; a task parks on its own word: %seq is the wake count it read before
; it tested its condition, so a signal between the test and the park
; is never lost.  Returns 1 when the deadline passed first
define linkonce_odr i32 @__ada_task_park(ptr %tcb, i32 %seq, i32 %budget, i64 %deadline) {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %expired = call i32 @__ada_wait_word(ptr %wp, i32 %seq, ptr %pp, i32 %budget, i64 %deadline)
  ret i32 %expired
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

define linkonce_odr ptr @__ada_task_wrapper(ptr %tcb) {
entry:
  store ptr %tcb, ptr @__self_task
  %namep = getelementptr i8, ptr %tcb, i64 112  ; Task_Control_Block.NAME
  %name = load ptr, ptr %namep
  %unnamed = icmp eq ptr %name, null
  br i1 %unnamed, label %run, label %setname
setname:
  %len = call i64 @strlen(ptr %name)
  %long = icmp ugt i64 %len, 15
  %cut = sub i64 %len, 15
  %skip = select i1 %long, i64 %cut, i64 0
  %tail = getelementptr i8, ptr %name, i64 %skip
  %self = call i64 @pthread_self()
  %_sn = call i32 @pthread_setname_np(i64 %self, ptr %tail)
  br label %run
run:
  %fp = getelementptr i8, ptr %tcb, i64 0  ; Task_Control_Block.BODY_FUNCTION
  %func = load ptr, ptr %fp
  %1 = getelementptr i8, ptr %tcb, i64 8  ; Task_Control_Block.PARENT_FRAME
  %frame = load ptr, ptr %1
  %_r = call ptr %func(ptr %frame, ptr %tcb)
  call void @__ada_sec_stack_drop()
  call void @__ada_rt_lock()
  call void @__ada_task_complete(ptr %tcb, i8 1)  ; dependents already awaited
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %waspassive = icmp ne i8 %p, 0
  br i1 %waspassive, label %out, label %dec
dec:
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  call void @__ada_awake_dec(ptr %mrec)
  br label %out
out:
  call void @__ada_rt_unlock()
  ret ptr null
}

define linkonce_odr ptr @__ada_task_create(ptr %task_func, ptr %parent_frame, ptr %master, ptr %name) {
entry:
  %cand = load ptr, ptr @__tcb_free
  %fresh = icmp eq ptr %cand, null
  br i1 %fresh, label %alloc, label %reuse
alloc:
  %new = call ptr @aligned_alloc (i64 64, i64 192)
  br label %init
reuse:
  %tfl = getelementptr i8, ptr %cand, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %tfn = load ptr, ptr %tfl  ; freelist threads the all-tasks link
  store ptr %tfn, ptr @__tcb_free
  br label %init
init:
  %tcb = phi ptr [ %new, %alloc ], [ %cand, %reuse ]
  call void @llvm.memset.p0.i64(ptr align 64 %tcb, i8 0, i64 192, i1 false)
  %fp = getelementptr i8, ptr %tcb, i64 0  ; Task_Control_Block.BODY_FUNCTION
  store ptr %task_func, ptr %fp
  %1 = getelementptr i8, ptr %tcb, i64 8  ; Task_Control_Block.PARENT_FRAME
  store ptr %parent_frame, ptr %1
  %wep = getelementptr i8, ptr %tcb, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  store i64 -1, ptr %wep
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  store ptr %master, ptr %mp
  %nmp = getelementptr i8, ptr %tcb, i64 112  ; Task_Control_Block.NAME
  store ptr %name, ptr %nmp
  %reg_next = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  br label %reg
reg:
  %reg_head = load atomic ptr, ptr @__all_tasks acquire, align 8
  store ptr %reg_head, ptr %reg_next
  %reg_swap = cmpxchg ptr @__all_tasks, ptr %reg_head, ptr %tcb release monotonic
  %reg_won = extractvalue { ptr, i1 } %reg_swap, 1
  br i1 %reg_won, label %chkmaster, label %reg
chkmaster:
  %nomaster = icmp eq ptr %master, null
  br i1 %nomaster, label %out, label %depreg
depreg:
  %dep_next = getelementptr i8, ptr %tcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %mdhp = getelementptr i8, ptr %master, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  br label %dep
dep:
  %dep_head = load atomic ptr, ptr %mdhp acquire, align 8
  store ptr %dep_head, ptr %dep_next
  %dep_swap = cmpxchg ptr %mdhp, ptr %dep_head, ptr %tcb release monotonic
  %dep_won = extractvalue { ptr, i1 } %dep_swap, 1
  br i1 %dep_won, label %out, label %dep
out:
  ret ptr %tcb
}

define linkonce_odr void @__ada_task_activate(ptr %tcb, i64 %stack) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %done, label %chk
chk:
  %tid0_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %tid0 = load ptr, ptr %tid0_slot
  %already = icmp ne ptr %tid0, null
  br i1 %already, label %done, label %cmpchk
cmpchk:
  %cmp0_slot = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  %cmp0 = load i8, ptr %cmp0_slot
  %wascmp = icmp ne i8 %cmp0, 0
  br i1 %wascmp, label %done, label %go
go:
  %abort_slot = getelementptr i8, ptr %tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %abort_flag = load atomic i8, ptr %abort_slot monotonic, align 1
  %was_aborted = icmp ne i8 %abort_flag, 0
  br i1 %was_aborted, label %aborted, label %live
aborted:
  call void @__ada_rt_lock()
  %aborted_state = getelementptr i8, ptr %tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  store atomic i8 1, ptr %aborted_state release, align 1
  call void @__ada_task_complete(ptr %tcb, i8 1)
  call void @__ada_rt_unlock()
  br label %done
live:
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  %nom = icmp eq ptr %mrec, null
  br i1 %nom, label %spawn, label %inc
inc:
  %ap = getelementptr i8, ptr %mrec, i64 24  ; Master_Record.AWAKE_COUNT
  %_a = atomicrmw add ptr %ap, i64 1 monotonic
  br label %spawn
spawn:
  store atomic i8 1, ptr @__ada_tasks_started release, align 1
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %rc = call i32 @__ada_rt_thread_spawn(ptr %tid_slot, ptr %tcb, i64 %stack)
  %failed = icmp ne i32 %rc, 0
  br i1 %failed, label %nothread, label %ran
ran:
  %_thup = atomicrmw add ptr @__ada_task_threads, i32 1 monotonic
  br label %done
nothread:
  call void @__ada_rt_lock()
  %as_slot = getelementptr i8, ptr %tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  store atomic i8 2, ptr %as_slot release, align 1
  call void @__ada_task_complete(ptr %tcb, i8 1)
  call void @__ada_awake_dec(ptr %mrec)
  call void @__ada_rt_unlock()
  br label %done
done:
  ret void
}

define linkonce_odr i8 @__ada_activation_wait(ptr %tcb) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %null_tcb, label %loop
null_tcb:
  ret i8 1
loop:
  %seq = call i32 @__ada_task_wake_seq(ptr %tcb)
  %as_slot = getelementptr i8, ptr %tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  %st = load atomic i8, ptr %as_slot acquire, align 1
  %pending = icmp eq i8 %st, 0
  br i1 %pending, label %wait, label %ready
wait:
  %_w = call i32 @__ada_task_park(ptr %tcb, i32 %seq, i32 64, i64 9223372036854775807)  ; no spin preceded this wait
; a woken activator would otherwise preempt the task that woke it and
;   run ahead of a body that has not had a single instruction yet
  call void @__ada_rt_yield()
  br label %loop
ready:
  ret i8 %st
}

define linkonce_odr ptr @__ada_self() nounwind willreturn {
entry:
  %tcb = load ptr, ptr @__self_task
  ret ptr %tcb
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

define linkonce_odr void @__ada_awake_dec(ptr %rec) {
entry:
  %n = icmp eq ptr %rec, null
  br i1 %n, label %done, label %dec
dec:
  %ap = getelementptr i8, ptr %rec, i64 24  ; Master_Record.AWAKE_COUNT
  %a = atomicrmw sub ptr %ap, i64 1 monotonic
  %a1 = sub i64 %a, 1
  %zero = icmp sle i64 %a1, 0
  br i1 %zero, label %casc, label %done
casc:
  call void @__ada_master_signal_dependents(ptr %rec)
  %op = getelementptr i8, ptr %rec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %try
try:
  call void @__ada_try_passify(ptr %owner)
  br label %done
done:
  ret void
}

define linkonce_odr void @__ada_try_passify(ptr %tcb) {
entry:
  %atp = getelementptr i8, ptr %tcb, i64 59  ; Task_Control_Block.AWAITING_TERMINATE_ALTERNATIVE
  %at = load i8, ptr %atp
  %notat = icmp eq i8 %at, 0
  br i1 %notat, label %done, label %chkp
chkp:
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %already = icmp ne i8 %p, 0
  br i1 %already, label %done, label %chkq
chkq:
  %qp = getelementptr i8, ptr %tcb, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %q = load atomic ptr, ptr %qp seq_cst, align 8
  %hascall = icmp ne ptr %q, null
  br i1 %hascall, label %done, label %chkown
chkown:
  %ohp = getelementptr i8, ptr %tcb, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  %ohead = load ptr, ptr %ohp
  br label %oloop
oloop:
  %orec = phi ptr [ %ohead, %chkown ], [ %onext, %ostep ]
  %oend = icmp eq ptr %orec, null
  br i1 %oend, label %passify, label %obody
obody:
  %oap = getelementptr i8, ptr %orec, i64 24  ; Master_Record.AWAKE_COUNT
  %oa = load atomic i64, ptr %oap monotonic, align 8
  %busy = icmp sgt i64 %oa, 0
  br i1 %busy, label %done, label %ostep
ostep:
  %onp = getelementptr i8, ptr %orec, i64 40  ; Master_Record.OWNER_NEXT
  %onext = load ptr, ptr %onp
  br label %oloop
passify:
  store atomic i8 1, ptr %pp seq_cst, align 1  ; passive
  call void @__ada_task_signal(ptr %tcb)
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  call void @__ada_awake_dec(ptr %mrec)
  br label %done
done:
  ret void
}

define linkonce_odr void @__ada_unpassify(ptr %tcb) {
entry:
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %notp = icmp eq i8 %p, 0
  br i1 %notp, label %done, label %wake
wake:
  store i8 0, ptr %pp  ; awake again
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  %nom = icmp eq ptr %mrec, null
  br i1 %nom, label %done, label %inc
inc:
  %ap = getelementptr i8, ptr %mrec, i64 24  ; Master_Record.AWAKE_COUNT
  %_a = atomicrmw add ptr %ap, i64 1 monotonic
  %op = getelementptr i8, ptr %mrec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %up
up:
  call void @__ada_unpassify(ptr %owner)
  br label %done
done:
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

define linkonce_odr ptr @__ada_task_start(ptr %task_func, ptr %parent_frame, ptr %master, ptr %name, i64 %stack, ptr %object) {
entry:
  %tcb = call ptr @__ada_task_create(ptr %task_func, ptr %parent_frame, ptr %master, ptr %name)
  %object_slot = getelementptr i8, ptr %tcb, i64 152  ; Task_Control_Block.OBJECT
  store ptr %object, ptr %object_slot  ; the object the task belongs to
  call void @__ada_task_activate(ptr %tcb, i64 %stack)
  %st = call i8 @__ada_activation_wait(ptr %tcb)
  %failed = icmp eq i8 %st, 2
  br i1 %failed, label %raise, label %done
raise:
  %exc = ptrtoint ptr @__exc.tasking_error to i64
  call void @__ada_raise(i64 %exc)
  unreachable
done:
  ret ptr %tcb
}

define linkonce_odr i8 @__ada_queue_unlink(ptr %qhp, ptr %rv) {
entry:
  %head0 = load ptr, ptr %qhp
  br label %wl
wl:
  %cur = phi ptr [ %head0, %entry ], [ %nx, %adv ]
  %prev = phi ptr [ null, %entry ], [ %cur, %adv ]
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %notfound, label %chk
chk:
  %ismatch = icmp eq ptr %cur, %rv
  br i1 %ismatch, label %remove, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  br label %wl
remove:
  %curnxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %curnx = load ptr, ptr %curnxp
  %ph = icmp eq ptr %prev, null
  br i1 %ph, label %rmhead, label %rmmid
rmhead:
  store atomic ptr %curnx, ptr %qhp monotonic, align 8
  br label %found
rmmid:
  %prevnxp = getelementptr i8, ptr %prev, i64 32  ; Rendezvous_Record.NEXT
  store ptr %curnx, ptr %prevnxp
  br label %found
found:
  ret i8 1
notfound:
  ret i8 0
}

define linkonce_odr i1 @__ada_caller_abandoned(ptr %self) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %no, label %ask
ask:
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  %ap = load i8, ptr %apf
  %ab = icmp ne i8 %ap, 0
  ret i1 %ab
no:
  ret i1 false
}

define linkonce_odr i1 @__ada_task_dead(ptr %tcb) {
entry:
  %c = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  %cv = load i8, ptr %c
  %t = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  %tv = load i8, ptr %t
  %a = getelementptr i8, ptr %tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %av = load i8, ptr %a
  %o1 = or i8 %cv, %tv
  %over = icmp ne i8 %o1, 0
  %abnormal = icmp eq i8 %av, 1
  %r = or i1 %over, %abnormal
  ret i1 %r
}

define linkonce_odr i8 @__ada_open_entry(ptr %self, i64 %entry_idx) {
entry:
  %olp = getelementptr i8, ptr %self, i64 80  ; Task_Control_Block.OPEN_ENTRY_LIST
  %ol = load ptr, ptr %olp
  %noset = icmp eq ptr %ol, null
  br i1 %noset, label %none, label %init
init:
  %cnt = load i64, ptr %ol  ; the open-entry list counts itself first
  br label %wl
wl:
  %i = phi i64 [ 0, %init ], [ %i1, %adv ]
  %more = icmp slt i64 %i, %cnt
  br i1 %more, label %chk, label %none
chk:
  %i1 = add i64 %i, 1
  %ep = getelementptr i64, ptr %ol, i64 %i1
  %ev = load i64, ptr %ep
  %m = icmp eq i64 %ev, %entry_idx
  br i1 %m, label %found, label %adv
adv:
  br label %wl
found:
  ret i8 1
none:
  ret i8 0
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

; the lock word is 0 free, -1 held exclusively, n > 0 with n readers
define linkonce_odr void @__ada_prot_lock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_lock_shared(ptr %po) {
entry:
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %cur = load atomic i32, ptr %lw acquire, align 4
  %free = icmp sge i32 %cur, 0
  br i1 %free, label %join, label %busy
join:
  %next = add i32 %cur, 1
  %got = cmpxchg ptr %lw, i32 %cur, i32 %next acquire monotonic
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
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 -1, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_prot_unlock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_unlock_shared(ptr %po) {
entry:
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  %was = atomicrmw sub ptr %lw, i32 1 seq_cst
  %last = icmp eq i32 %was, 1
  br i1 %last, label %wake, label %out
wake:
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  br label %out
out:
  ret void
}

; RM 9.5.3: every queued caller of every entry of the object is
; completed with the identity given, in arrival order
define linkonce_odr void @__ada_prot_release(ptr %po, i64 %eid) {
entry:
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %loop
loop:
  %cur = load ptr, ptr %qp
  %done = icmp eq ptr %cur, null
  br i1 %done, label %out, label %rel
rel:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  store ptr %nx, ptr %qp
  %ep = getelementptr i8, ptr %cur, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %eid, ptr %ep
  %cp = getelementptr i8, ptr %cur, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %cur, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  br label %loop
out:
  ret void
}

; RM 9.5.3(13): the service loop closes a protected action.  It walks
; the queue in arrival order, runs the first call whose barrier is
; open, and starts again -- so a body that opens another barrier is
; served in the same action -- until no queued call has an open
; barrier.  The lock is held on entry and released before the return.
define linkonce_odr void @__ada_prot_service(ptr %po) {
  call void @__ada_prot_serve(ptr %po)
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_drain()
  ret void
}

; the pass itself, which leaves the lock held
define linkonce_odr void @__ada_prot_serve(ptr %po) {
entry:
  %err = alloca i64, align 8
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  %tp = getelementptr i8, ptr %po, i64 24  ; Protected_Header.ENTRY_TABLE
  %fp = getelementptr i8, ptr %po, i64 16  ; Protected_Header.PARENT_FRAME
  %table = load ptr, ptr %tp
  %frame = load ptr, ptr %fp
  %notable = icmp eq ptr %table, null
  br i1 %notable, label %release, label %restart
restart:
  store i64 0, ptr %err
  br label %walk
walk:
  %linkp = phi ptr [ %qp, %restart ], [ %nxp, %skip ]
  %cur = load ptr, ptr %linkp
  %end = icmp eq ptr %cur, null
  br i1 %end, label %release, label %test
test:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %ip = getelementptr i8, ptr %cur, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %idx = load i64, ptr %ip
  %slot = sdiv i64 %idx, 1000
  %bp = getelementptr { ptr, ptr }, ptr %table, i64 %slot, i32 0
  %barrier = load ptr, ptr %bp
  %open = call i1 %barrier(ptr %frame, ptr %po, i64 %idx, ptr %err)
  %eid = load i64, ptr %err
  %raised = icmp ne i64 %eid, 0
  br i1 %raised, label %barrier_raised, label %chosen
chosen:
  br i1 %open, label %serve, label %skip
skip:
  br label %walk
serve:
  %nx = load ptr, ptr %nxp
  store ptr %nx, ptr %linkp
  %ep = getelementptr { ptr, ptr }, ptr %table, i64 %slot, i32 1
  %body = load ptr, ptr %ep
  %_ran = call ptr %body(ptr %frame, ptr %po, i64 %idx, ptr %cur)
; RM 9.5.4: a body that requeued its caller hands the record back, and
; the call is not complete -- it is queued again, under its new index
  %moved = icmp ne ptr %_ran, null
  br i1 %moved, label %restart, label %complete
complete:
  %cp = getelementptr i8, ptr %cur, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %cur, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  br label %restart
; RM 9.5.3(7): an exception in a barrier gives Program_Error to every
; caller queued on the object, the one that triggered this pass first
barrier_raised:
  %pe = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_prot_release(ptr %po, i64 %pe)
  br label %release
release:
  ret void
}

; one entry call for the plain, conditional and timed forms (RM 9.5.3,
; 9.7.2, 9.7.3): the deadline is 0, never, or the moment a timed call
; gives up.  The call is queued and the service pass the queueing
; starts serves it when its barrier is open -- on the caller's own
; thread, with no context switch at all.  What differs is what happens
; when that pass leaves it queued: the conditional form withdraws it
; at once, the timed form at the deadline, and the plain form waits.
; Withdrawal retakes the object's lock, so a body that is being run
; for this call has already stored the completion word by then and
; the call counts as accepted.  The result is 1 when the body ran and
; 0 when the call was withdrawn
define linkonce_odr i8 @__ada_prot_entry_call(ptr %po, i64 %idx, ptr %params, i64 %deadline) {
entry:
  %self = call ptr @__ada_self()
  %rv = alloca i8, i64 80, align 8
  call void @__ada_rv_init(ptr %rv, ptr %po, i64 %idx, ptr %params)
  %rtkp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store i8 1, ptr %rtkp
  %rdlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 %deadline, ptr %rdlp
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  %xp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  call void @__ada_prot_lock(ptr %po)
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  %gone = load i8, ptr %dp
  %dead = icmp ne i8 %gone, 0
  br i1 %dead, label %finalized, label %queue
finalized:
  call void @__ada_prot_unlock(ptr %po)
  %peid = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %peid)
  unreachable
queue:
  call void @__ada_queue_append(ptr %qp, ptr %rv)
  call void @__ada_prot_service(ptr %po)
  %state = load atomic i32, ptr %cp acquire, align 4
  %ran = icmp ne i32 %state, 0
  br i1 %ran, label %taken, label %pending
pending:
  %conditional = icmp eq i64 %deadline, 0
  br i1 %conditional, label %withdraw, label %wait
; RM 9.10: while it waits the call is pending on the object, so the
;   caller's aborter withdraws it and marks the record; an abort marked
;   before the slot was filled is answered by the recall below
wait:
  call void @__ada_register_pending(ptr %self, ptr %rv)
  %spurned = call i1 @__ada_caller_abandoned(ptr %self)
  br i1 %spurned, label %withdraw, label %park
park:
  %qbudget = call i32 @__ada_spin_budget()
  %expired = call i32 @__ada_wait_word(ptr %cp, i32 0, ptr %wp, i32 %qbudget, i64 %deadline)
  %late = icmp ne i32 %expired, 0
  br i1 %late, label %withdraw, label %taken
withdraw:
  %removed = call i8 @__ada_rv_withdraw(ptr %rv)
  %cancelled = icmp ne i8 %removed, 0
  br i1 %cancelled, label %withdrawn, label %served
; a call no longer on the object's queue was taken, or requeued to
;   another entry that has yet to complete it
served:
  %_sw = call i32 @__ada_wait_word(ptr %cp, i32 0, ptr %wp, i32 0, i64 9223372036854775807)
  br label %taken
withdrawn:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %po, i8 1)
  ret i8 0
taken:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %po, i8 1)
  %outcome = load atomic i32, ptr %cp acquire, align 4
  %recalled = icmp eq i32 %outcome, 2
  br i1 %recalled, label %spurned_out, label %complete
spurned_out:
  ret i8 0
complete:
  %eid = load i64, ptr %xp
  %raised = icmp ne i64 %eid, 0
  br i1 %raised, label %reraise, label %out
reraise:
  %eid_mp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  %eid_m = load ptr, ptr %eid_mp
  call void @__ada_message_import(ptr %eid_m)
  call void @__ada_raise(i64 %eid)
  unreachable
out:
  ret i8 1
}

; RM 9.5.4: a requeue hands the call -- its record and its parameter
; block -- to another entry, and the caller goes on waiting on the
; record until that entry completes it.  A call requeued out of a
; protected action waits on the thread that ran it until the action's
; lock is released, so no other object is locked inside an action
@__requeued_to_protected = linkonce_odr thread_local(initialexec) global ptr null
@__requeued_to_tasks = linkonce_odr thread_local(initialexec) global ptr null

; the record names the server it is queued on and how that server
; locks its queue; whether the caller may still withdraw it is
; written with them
define linkonce_odr void @__ada_requeue_aim(ptr %rv, ptr %target, i64 %idx, i8 %kind, i8 %abort) nounwind {
  %ip = getelementptr i8, ptr %rv, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  store i64 %idx, ptr %ip
  %np = getelementptr i8, ptr %rv, i64 32  ; Rendezvous_Record.NEXT
  store ptr null, ptr %np
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store atomic i8 %kind, ptr %kp seq_cst, align 1
  %cp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  store atomic i8 %abort, ptr %cp seq_cst, align 1
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  store atomic i8 1, ptr %rqp seq_cst, align 1
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  store atomic ptr %target, ptr %tp seq_cst, align 8
  ret void
}

; the caller's aborter finds the call through the caller's pending
; target: the target is cleared first and written last, so a reader
; that sees it unchanged across the kind has a matching pair.  A call
; requeued without abort is no longer pending on anything an abort can
; withdraw it from
define linkonce_odr void @__ada_requeue_publish(ptr %rv, ptr %target, i8 %kind, i8 %abort) nounwind {
entry:
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %anonymous = icmp eq ptr %caller, null
  br i1 %anonymous, label %done, label %clear
clear:
  %ptp = getelementptr i8, ptr %caller, i64 136  ; Task_Control_Block.PENDING_TARGET
  store atomic ptr null, ptr %ptp seq_cst, align 8
  %settled = icmp eq i8 %abort, 0
  br i1 %settled, label %done, label %name
name:
  %pkp = getelementptr i8, ptr %caller, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  store atomic i8 %kind, ptr %pkp seq_cst, align 1
  store atomic ptr %target, ptr %ptp seq_cst, align 8
  br label %done
done:
  ret void
}

; RM 9.5.4(13-14): a call requeued with abort is cancelled when its
; caller has been aborted, and keeps the expiration time of its timed
; or conditional call, which may already have passed
define linkonce_odr i1 @__ada_requeue_aborted(ptr %caller, i8 %abort) {
entry:
  %willing = icmp ne i8 %abort, 0
  br i1 %willing, label %ask, label %no
ask:
  %gone = call i1 @__ada_caller_abandoned(ptr %caller)
  ret i1 %gone
no:
  ret i1 false
}

define linkonce_odr i1 @__ada_requeue_late(i64 %deadline, i8 %abort) {
entry:
  %willing = icmp ne i8 %abort, 0
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %both = and i1 %willing, %timed
  br i1 %both, label %clock, label %no
clock:
  %now = call i64 @__ada_rt_now_us()
  %past = icmp sge i64 %now, %deadline
  ret i1 %past
no:
  ret i1 false
}

define linkonce_odr void @__ada_requeue_cancel(ptr %rv) {
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 2, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
}

; a caller withdraws its call from wherever the call is queued now:
; it locks the server the record names and reads the record again,
; and when a requeue moved the call meanwhile it follows it.  A call
; requeued without abort, or one being served, stays
define linkonce_odr i8 @__ada_rv_withdraw(ptr %rv) {
entry:
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  br label %look
look:
  %can = load atomic i8, ptr %canp seq_cst, align 1
  %settled = icmp eq i8 %can, 0
  br i1 %settled, label %kept, label %where
where:
  %tgt = load atomic ptr, ptr %tp seq_cst, align 8
  %kind = load atomic i8, ptr %kp seq_cst, align 1
  %object = icmp ne i8 %kind, 0
  br i1 %object, label %lock_object, label %lock_task
lock_task:
  call void @__ada_task_lock(ptr %tgt)
  %tqhp = getelementptr i8, ptr %tgt, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  br label %held
lock_object:
  call void @__ada_prot_lock(ptr %tgt)
  %pqhp = getelementptr i8, ptr %tgt, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %held
held:
  %qhp = phi ptr [ %tqhp, %lock_task ], [ %pqhp, %lock_object ]
  %tgt2 = load atomic ptr, ptr %tp seq_cst, align 8
  %kind2 = load atomic i8, ptr %kp seq_cst, align 1
  %can2 = load atomic i8, ptr %canp seq_cst, align 1
  %same_target = icmp eq ptr %tgt2, %tgt
  %same_kind = icmp eq i8 %kind2, %kind
  %same = and i1 %same_target, %same_kind
  %still = icmp ne i8 %can2, 0
  %pullable = and i1 %same, %still
  br i1 %pullable, label %pull, label %let_go
pull:
  %rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %rv)
  br label %let_go
let_go:
  %found = phi i8 [ 0, %held ], [ %rm, %pull ]
  br i1 %object, label %unlock_object, label %unlock_task
unlock_object:
  call void @__ada_prot_unlock(ptr %tgt)
  br label %judge
unlock_task:
  call void @__ada_task_unlock(ptr %tgt)
  br label %judge
judge:
  br i1 %same, label %answer, label %look
answer:
  ret i8 %found
kept:
  ret i8 0
}

; the pending slot a protected call fills names where the call is now,
; read again until a requeue no longer moves it underneath
define linkonce_odr void @__ada_register_pending(ptr %self, ptr %rv) {
entry:
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  br label %read
read:
  %can = load atomic i8, ptr %canp seq_cst, align 1
  %tgt = load atomic ptr, ptr %tp seq_cst, align 8
  %kind = load atomic i8, ptr %kp seq_cst, align 1
  %settled = icmp eq i8 %can, 0
  %slot = select i1 %settled, ptr null, ptr %rv
  call void @__ada_set_pending_rendezvous(ptr %self, ptr %slot, ptr %tgt, i8 %kind)
  %can2 = load atomic i8, ptr %canp seq_cst, align 1
  %tgt2 = load atomic ptr, ptr %tp seq_cst, align 8
  %kind2 = load atomic i8, ptr %kp seq_cst, align 1
  %same_can = icmp eq i8 %can2, %can
  %same_target = icmp eq ptr %tgt2, %tgt
  %same_kind = icmp eq i8 %kind2, %kind
  %same_place = and i1 %same_target, %same_kind
  %same = and i1 %same_place, %same_can
  br i1 %same, label %done, label %read
done:
  ret void
}

; the call joins the task's queue; a task that can no longer accept it
; completes it at once with Tasking_Error for the caller.  A call
; requeued with abort whose caller has been aborted, or whose deadline
; has passed while the task does not offer the entry, is withdrawn
define linkonce_odr void @__ada_requeue_on_task(ptr %task, ptr %rv, i64 %idx, i8 %abort) {
entry:
  %qhp = getelementptr i8, ptr %task, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  call void @__ada_task_lock(ptr %task)
  %dead = call i1 @__ada_task_dead(ptr %task)
  br i1 %dead, label %refused, label %queue
refused:
  call void @__ada_task_unlock(ptr %task)
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %ep = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %ep
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
queue:
  call void @__ada_requeue_aim(ptr %rv, ptr %task, i64 %idx, i8 0, i8 %abort)
  call void @__ada_queue_append(ptr %qhp, ptr %rv)
  call void @__ada_requeue_publish(ptr %rv, ptr %task, i8 0, i8 %abort)
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %aborted = call i1 @__ada_requeue_aborted(ptr %caller, i8 %abort)
  br i1 %aborted, label %pull, label %timing
timing:
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  %deadline = load i64, ptr %dlp
  %late = call i1 @__ada_requeue_late(i64 %deadline, i8 %abort)
  br i1 %late, label %offered, label %keep
offered:
  %wep = getelementptr i8, ptr %task, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  %we = load i64, ptr %wep
  %bare = icmp eq i64 %we, %idx
  br i1 %bare, label %keep, label %selective
selective:
  %sel = icmp eq i64 %we, -2
  br i1 %sel, label %open, label %pull
open:
  %oc = call i8 @__ada_open_entry(ptr %task, i64 %idx)
  %opened = icmp ne i8 %oc, 0
  br i1 %opened, label %keep, label %pull
pull:
  %_rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %rv)
  call void @__ada_task_unlock(ptr %task)
  call void @__ada_requeue_cancel(ptr %rv)
  ret void
keep:
  call void @__ada_task_unlock(ptr %task)
  %pasp = getelementptr i8, ptr %task, i64 60  ; Task_Control_Block.PASSIVE
  %pas = load atomic i8, ptr %pasp seq_cst, align 1
  %dozing = icmp ne i8 %pas, 0
  br i1 %dozing, label %rouse, label %signal
rouse:
  call void @__ada_rt_lock()
  call void @__ada_unpassify(ptr %task)
  call void @__ada_rt_unlock()
  br label %signal
signal:
  call void @__ada_task_signal(ptr %task)
  ret void
}

; the call joins the object's queue and the object is served at once,
; as for a call; a finalized object gives the caller Program_Error.
; What the record says of its caller is read while the call is still
; queued, since a pass that completes it lets the caller return
define linkonce_odr void @__ada_requeue_on_protected(ptr %po, ptr %rv, i64 %idx, i8 %abort) {
entry:
  call void @__ada_prot_lock(ptr %po)
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  %gone = load i8, ptr %dp
  %dead = icmp ne i8 %gone, 0
  br i1 %dead, label %refused, label %queue
refused:
  call void @__ada_prot_unlock(ptr %po)
  %pe = ptrtoint ptr @__exc.program_error to i64
  %ep = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %pe, ptr %ep
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
queue:
  call void @__ada_requeue_aim(ptr %rv, ptr %po, i64 %idx, i8 1, i8 %abort)
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  call void @__ada_queue_append(ptr %qp, ptr %rv)
  call void @__ada_requeue_publish(ptr %rv, ptr %po, i8 1, i8 %abort)
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  %deadline = load i64, ptr %dlp
  call void @__ada_prot_serve(ptr %po)
  %aborted = call i1 @__ada_requeue_aborted(ptr %caller, i8 %abort)
  %late = call i1 @__ada_requeue_late(i64 %deadline, i8 %abort)
  %quit = or i1 %aborted, %late
  br i1 %quit, label %pull, label %release
pull:
  %rm = call i8 @__ada_queue_unlink(ptr %qp, ptr %rv)
  %was = icmp ne i8 %rm, 0
  br i1 %was, label %cancel, label %release
cancel:
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_cancel(ptr %rv)
  call void @__ada_requeue_drain()
  ret void
release:
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_drain()
  ret void
}

; run when a protected action's lock has been released: every call it
; requeued elsewhere joins its new queue now
define linkonce_odr void @__ada_requeue_drain() {
entry:
  br label %objects
objects:
  %p = load ptr, ptr @__requeued_to_protected
  %pnone = icmp eq ptr %p, null
  br i1 %pnone, label %tasks, label %pmove
pmove:
  %pnp = getelementptr i8, ptr %p, i64 32  ; Rendezvous_Record.NEXT
  %pnext = load ptr, ptr %pnp
  store ptr %pnext, ptr @__requeued_to_protected
  %ptp = getelementptr i8, ptr %p, i64 0  ; Rendezvous_Record.TARGET_TASK
  %po = load ptr, ptr %ptp
  %pip = getelementptr i8, ptr %p, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %pidx = load i64, ptr %pip
  %pcp = getelementptr i8, ptr %p, i64 73  ; Rendezvous_Record.CANCELLABLE
  %pabort = load i8, ptr %pcp
  call void @__ada_requeue_on_protected(ptr %po, ptr %p, i64 %pidx, i8 %pabort)
  br label %objects
tasks:
  %t = load ptr, ptr @__requeued_to_tasks
  %tnone = icmp eq ptr %t, null
  br i1 %tnone, label %done, label %tmove
tmove:
  %tnp = getelementptr i8, ptr %t, i64 32  ; Rendezvous_Record.NEXT
  %tnext = load ptr, ptr %tnp
  store ptr %tnext, ptr @__requeued_to_tasks
  %ttp = getelementptr i8, ptr %t, i64 0  ; Rendezvous_Record.TARGET_TASK
  %task = load ptr, ptr %ttp
  %tip = getelementptr i8, ptr %t, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %tidx = load i64, ptr %tip
  %tcp = getelementptr i8, ptr %t, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tabort = load i8, ptr %tcp
  call void @__ada_requeue_on_task(ptr %task, ptr %t, i64 %tidx, i8 %tabort)
  br label %objects
done:
  ret void
}

; ---- Enumeration'IMAGE: the table row for POS ----
define linkonce_odr {ptr, ptr} @__ada_enum_image(ptr nocapture readonly %tab, i32 %n, i32 %pos) nounwind willreturn memory(argmem: read) {
entry:
  %under = icmp slt i32 %pos, 0
  %over = icmp sge i32 %pos, %n
  %outside = or i1 %under, %over
  br i1 %outside, label %none, label %hit
hit:
  %d_at = getelementptr inbounds {ptr, i32}, ptr %tab, i32 %pos, i32 0
  %d = load ptr, ptr %d_at
  %l_at = getelementptr inbounds {ptr, i32}, ptr %tab, i32 %pos, i32 1
  %l = load i32, ptr %l_at
  br label %done
none:
  br label %done
done:
  %data = phi ptr [ %d, %hit ], [ null, %none ]
  %len = phi i32 [ %l, %hit ], [ 0, %none ]
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %len, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %data, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__client__request_error = linkonce_odr constant [29 x i8] c"SPARROW.CLIENT.REQUEST_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"
@__exc.sparrow__metrics__invalid_metric = linkonce_odr constant [31 x i8] c"SPARROW.METRICS.INVALID_METRIC\00"



; External Ada subprogram declarations
declare void @sparrow__buffers__free_s2370060905(ptr nonnull)
declare void @sparrow__buffers__free_s3262354864(ptr nonnull)
declare void @sparrow__buffers__allocate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__truncate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull dereferenceable(21), i16)
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull dereferenceable(21), i32, i32)
@sparrow__client__default_settings = external global ptr
declare i32 @sparrow__client__status_s3065937977(ptr nonnull readonly dereferenceable(1677))
declare i32 @sparrow__client__version_s3065937977(ptr nonnull readonly dereferenceable(1677))
declare {ptr, ptr} @sparrow__client__content_s4030174306(ptr nonnull readonly dereferenceable(1677))
declare {ptr, ptr} @sparrow__client__header_s3097689088(ptr nonnull readonly dereferenceable(1677), {ptr, ptr})
declare void @sparrow__client__get_s3337539119({ptr, ptr}, ptr nonnull dereferenceable(1677), {ptr, ptr}, ptr nonnull readonly dereferenceable(29))
declare void @sparrow__client__post_s3974973117({ptr, ptr}, {ptr, ptr}, ptr nonnull dereferenceable(1677), {ptr, ptr}, {ptr, ptr}, ptr nonnull readonly dereferenceable(29))
declare void @sparrow__client__send_s2754562025({ptr, ptr}, {ptr, ptr}, ptr nonnull dereferenceable(1677), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, ptr nonnull readonly dereferenceable(29))
@sparrow__client__form_media_type = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__client__url_encode_s2511072277({ptr, ptr})
@sparrow__encoding__empty = external global ptr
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
@sparrow__http__log__no_fields = external global {ptr, ptr}
declare void @sparrow__http__log__debug_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__info_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__warning_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__error_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__debug_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__info_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__warning_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__error_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__log__trace_fields_s3377647774(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__request_id_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__log__request_id_s3418849640(ptr nonnull readonly dereferenceable(159))
declare {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__trace_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__span_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__parent_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__trace_headers_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__log__trace_headers_s3418849640(ptr nonnull readonly dereferenceable(159))
declare ptr @sparrow__http__log__start_trace_s2968638132({ptr, ptr}, {ptr, ptr}, i8)
declare i8 @sparrow__http__log__valid_traceparent_s3862502820({ptr, ptr})
declare i8 @sparrow__http__log__valid_request_id_s3862502820({ptr, ptr})
declare i64 @sparrow__http__spans__now_s2894663203()
declare void @sparrow__http__spans__set_exporter_s2775160702({ptr, ptr}, double)
declare i8 @sparrow__http__spans__recording_s3439844926(ptr nonnull readonly dereferenceable(133))
declare void @sparrow__http__spans__start_s3539067599(i32, ptr, ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__spans__start_s2430184330(i32, ptr, ptr nonnull readonly dereferenceable(159), {ptr, ptr})
declare void @sparrow__http__spans__fail_s3272316229(ptr nonnull dereferenceable(932))
declare ptr @sparrow__http__spans__context_s4276835208(ptr nonnull readonly dereferenceable(932))
declare i8 @sparrow__http__spans__sampled_by_ratio_s3862502820({ptr, ptr})
declare void @sparrow__http__spans__finish_s3734746384(ptr nonnull readonly dereferenceable(768))
declare void @sparrow__http__spans__put_s4114229120(ptr nonnull, ptr nonnull dereferenceable(4), {ptr, ptr})
declare void @sparrow__io__process__read_clock_s2277500266(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__read_clock_s2454131600(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__read_monotonic_s2768053516(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__sleep_s2768053516(i64)
declare {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr}, {ptr, ptr})
declare i32 @sparrow__io__process__processor_count_s2162345698()
declare void @sparrow__io__process__prepare_networking_s4196202084(ptr nonnull dereferenceable(1))
declare void @sparrow__io__process__raise_descriptor_limit_s2701081346(ptr nonnull dereferenceable(4))
declare void @sparrow__io__process__log_s2428157781({ptr, ptr})
declare void @sparrow__io__process__write_error_s2428157781({ptr, ptr})
declare void @sparrow__io__process__stop_s2701081346(i32)
declare i8 @sparrow__json__builders__well_formed_s2396212094(ptr nonnull readonly dereferenceable(203), i32, i32)
declare i8 @sparrow__json__builders__complete_s2396212094(ptr nonnull readonly dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__begin_object_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__end_object_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__begin_array_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__end_array_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__key_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__value_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__value_s3767192164(ptr nonnull dereferenceable(203), i64, i32, i32)
declare void @sparrow__json__builders__value_s2991909351(ptr nonnull dereferenceable(203), double, i32, i32)
declare void @sparrow__json__builders__value_s4063040908(ptr nonnull dereferenceable(203), i8, i32, i32)
declare void @sparrow__json__builders__null_value_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__raw_value_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__member_s3056702607(ptr nonnull dereferenceable(203), {ptr, ptr}, {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__member_s2845580134(ptr nonnull dereferenceable(203), {ptr, ptr}, i64, i32, i32)
declare void @sparrow__json__builders__member_s3142835141(ptr nonnull dereferenceable(203), {ptr, ptr}, double, i32, i32)
declare void @sparrow__json__builders__member_s2771679190(ptr nonnull dereferenceable(203), {ptr, ptr}, i8, i32, i32)
declare void @sparrow__json__builders__null_member_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
@sparrow__logs__no_fields = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr}, i64)
declare {ptr, ptr} @sparrow__logs__field_s3738088511({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__logs__field_s4142691905({ptr, ptr}, i64)
declare void @sparrow__logs__log_s2918265702(i8, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__debug_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__info_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__warning_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__error_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__logs__enabled_s2965963150(i8)
declare void @sparrow__logs__start_s4179053747(ptr nonnull, i8, {ptr, ptr})
declare void @sparrow__logs__add_s4075418929(ptr nonnull, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__add_s3941665816(ptr nonnull, {ptr, ptr}, i64)
declare void @sparrow__logs__add_s3058316260(ptr nonnull, {ptr, ptr}, i64)
declare void @sparrow__logs__write_s2980442583(ptr nonnull)
declare {ptr, ptr} @sparrow__logs__format_line_s4274324660(i8, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__configure_s2561426150(i8, i8)
declare void @sparrow__logs__configure_output_s2632593752(i8, i64, i8)
declare void @sparrow__logs__flush_s3825267641()
declare void @sparrow__logs__set_sink_s3361721162({ptr, ptr})
@sparrow__metrics__no_labels = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__metrics__label_s3370258454({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__metrics___26_s4100564902({ptr, ptr}, {ptr, ptr})
@sparrow__metrics__no_counter = external global ptr
declare i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__add_s3350884508(ptr nonnull readonly dereferenceable(4), i32)
declare i64 @sparrow__metrics__value_s2204764152(ptr nonnull readonly dereferenceable(4))
@sparrow__metrics__no_gauge = external global ptr
declare i32 @sparrow__metrics__new_gauge_s4070558539({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__set_s3663832579(ptr nonnull readonly dereferenceable(4), i64)
declare void @sparrow__metrics__add_s3663832579(ptr nonnull readonly dereferenceable(4), i64)
declare i64 @sparrow__metrics__value_s2719050921(ptr nonnull readonly dereferenceable(4))
@sparrow__metrics__latency_bounds = external global {ptr, ptr}
@sparrow__metrics__no_histogram = external global ptr
declare i64 @sparrow__metrics__new_histogram_s2386800926({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__metrics__observe_s2889034727(ptr nonnull readonly dereferenceable(8), double)
declare void @sparrow__metrics__observe_s3896845488(ptr nonnull readonly dereferenceable(8), i64)
declare i64 @sparrow__metrics__count_s3734066730(ptr nonnull readonly dereferenceable(8))
declare void @sparrow__metrics__write_text_s2642611327(ptr nonnull dereferenceable(21))
@sparrow__metrics__text_media_type = external global {ptr, ptr}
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

  ; [sparrow-open_telemetry.ads:15:4]
  ; CONST Default_Endpoint : {ptr, ptr}
@sparrow__open_telemetry__default_endpoint.data = linkonce_odr constant [31 x i8] c"http://localhost:4318/v1/traces"
@sparrow__open_telemetry__default_endpoint.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 31 }
@sparrow__open_telemetry__default_endpoint = linkonce_odr constant {ptr, ptr} { ptr @sparrow__open_telemetry__default_endpoint.data, ptr @sparrow__open_telemetry__default_endpoint.bounds }
  ; [sparrow-open_telemetry.adb:17:4]
  ; CONST Exported : ptr
@sparrow__open_telemetry__exported = global [4 x i8] zeroinitializer, align 8
  ; [sparrow-open_telemetry.adb:19:4]
  ; CONST Dropped_Full : ptr
@sparrow__open_telemetry__dropped_full = global [4 x i8] zeroinitializer, align 8
  ; [sparrow-open_telemetry.adb:22:4]
  ; CONST Dropped_Failed : ptr
@sparrow__open_telemetry__dropped_failed = global [4 x i8] zeroinitializer, align 8
  ; [sparrow-open_telemetry.adb:27:4]
  ; VAR Service_Name : ptr
@sparrow__open_telemetry__service_name = global [24 x i8] zeroinitializer, align 8
  ; [sparrow-open_telemetry.adb:28:4]
  ; VAR Url : ptr
@sparrow__open_telemetry__url = global [24 x i8] zeroinitializer, align 8
  ; [sparrow-open_telemetry.adb:29:4]
  ; VAR Header_Lines : ptr
@sparrow__open_telemetry__header_lines = global [24 x i8] zeroinitializer, align 8
; Protected object: Queue
@sparrow__open_telemetry__queue = global [80 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Queue

; ============================================================
; PROCEDURE Open
  ; [sparrow-open_telemetry.adb:61:7]
; ============================================================
define void @sparrow__open_telemetry__queue__open_s3593564459(ptr %__po, i32 %p0, i32 %p1) {
entry:
  %limit_s12804 = alloca i32
  %batch_s12805 = alloca i32
  %t49 = alloca i64  ; element index
  %t58 = alloca [200 x i8]  ; array aggregate
  %t80 = alloca [200 x i8]  ; array aggregate
  %t92 = alloca [200 x i8]  ; array aggregate
  %t112 = alloca [32 x i8]  ; array aggregate
  %t117 = alloca [16 x i8]  ; array aggregate
  %t122 = alloca [16 x i8]  ; array aggregate
  %t129 = alloca [64 x i8]  ; array aggregate
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  store i32 %p0, ptr %limit_s12804
  store i32 %p1, ptr %batch_s12805
  ; [sparrow-open_telemetry.adb:62:10]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t9 = icmp eq ptr %a.data, null
  br i1 %t9, label %L3, label %L4
L4:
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
  %t23 = mul i64 %t22, 768  ; * element size
  %t24 = add i64 %t23, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__open_telemetry__span_array_access, ptr %a.bounds, i64 %t24)
  br label %L3
L3:
  store {ptr, ptr} zeroinitializer, ptr %sparrow__open_telemetry__queue__ring_s0
  ; [sparrow-open_telemetry.adb:63:10]
  ; ASSIGN Ring :=
  %t26 = load i32, ptr %limit_s12804
  %t27 = icmp sgt i32 1, %t26
  br i1 %t27, label %L5, label %L6
L6:
  %t30 = icmp sge i32 1, 1
  %t31 = icmp sle i32 1, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L8, label %L7, !prof !1
L7:
  br label %L9
L9:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; bound check
  unreachable
L8:
  %t36 = icmp sge i32 %t26, 1
  %t37 = icmp sle i32 %t26, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L11, label %L10, !prof !1
L10:
  br label %L9  ; bound check
L11:
  br label %L5
L5:
  %t39 = sext i32 1 to i64
  %t40 = sext i32 %t26 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = mul i64 %t44, 768  ; * element size
  %t46 = add i64 %t45, 8  ; the bounds lead the elements
  %t47 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__open_telemetry__span_array_access, i64 %t46)  ; collection pool
  %t48 = getelementptr i8, ptr %t47, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t48, i8 0, i64 %t45, i1 false)  ; array defaults
  %t51 = icmp uge i64 0, %t44
  br i1 %t51, label %L15, label %L12, !prof !5  ; -> loop.exit / loop.init
L12:
  store i64 0, ptr %t49
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L13
L13:
  %t53 = load i64, ptr %t49
  %t54 = mul i64 %t53, 768
  %t55 = getelementptr i8, ptr %t48, i64 %t54
  %t57 = getelementptr i8, ptr %t55, i64 133  ; Kind default
  store i8 1, ptr %t57
  call void @llvm.memset.p0.i64(ptr %t58, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t61 = icmp ne i32 1, 1
  br i1 %t61, label %L16, label %L17, !prof !0
L16:
  br label %L9  ; record component array default does not slide
L17:
  %t62 = getelementptr i8, ptr %t55, i64 134  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t62, ptr %t58, i64 200, i1 false)  ; Name default memcpy
  %t63 = add i32 0, 0
  %t66 = icmp sge i32 %t63, 0
  %t67 = icmp sle i32 %t63, 200
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L19, label %L18, !prof !1
L18:
  br label %L9  ; bound check
L19:
  %t69 = getelementptr i8, ptr %t55, i64 334  ; Name_Length default
  store i32 %t63, ptr %t69
  %t70 = add i32 0, 0
  %t71 = getelementptr i8, ptr %t55, i64 338  ; Started default
  %t72 = sext i32 %t70 to i64
  store i64 %t72, ptr %t71
  %t73 = add i32 0, 0
  %t74 = getelementptr i8, ptr %t55, i64 346  ; Ended default
  %t75 = sext i32 %t73 to i64
  store i64 %t75, ptr %t74
  %t77 = getelementptr i8, ptr %t55, i64 354  ; Failed default
  store i8 0, ptr %t77
  %t79 = getelementptr i8, ptr %t55, i64 355  ; Verb default
  store i8 0, ptr %t79
  call void @llvm.memset.p0.i64(ptr %t80, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t83 = icmp ne i32 1, 1
  br i1 %t83, label %L20, label %L21, !prof !0
L20:
  br label %L9  ; record component array default does not slide
L21:
  %t84 = getelementptr i8, ptr %t55, i64 356  ; Route default
  call void @llvm.memcpy.p0.p0.i64(ptr %t84, ptr %t80, i64 200, i1 false)  ; Route default memcpy
  %t85 = add i32 0, 0
  %t88 = icmp sge i32 %t85, 0
  %t89 = icmp sle i32 %t85, 200
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L23, label %L22, !prof !1
L22:
  br label %L9  ; bound check
L23:
  %t91 = getelementptr i8, ptr %t55, i64 556  ; Route_Length default
  store i32 %t85, ptr %t91
  call void @llvm.memset.p0.i64(ptr %t92, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t95 = icmp ne i32 1, 1
  br i1 %t95, label %L24, label %L25, !prof !0
L24:
  br label %L9  ; record component array default does not slide
L25:
  %t96 = getelementptr i8, ptr %t55, i64 560  ; Path default
  call void @llvm.memcpy.p0.p0.i64(ptr %t96, ptr %t92, i64 200, i1 false)  ; Path default memcpy
  %t97 = add i32 0, 0
  %t100 = icmp sge i32 %t97, 0
  %t101 = icmp sle i32 %t97, 200
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L27, label %L26, !prof !1
L26:
  br label %L9  ; bound check
L27:
  %t103 = getelementptr i8, ptr %t55, i64 760  ; Path_Length default
  store i32 %t97, ptr %t103
  %t104 = add i32 0, 0
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L29, label %L28, !prof !1
L28:
  br label %L9  ; bound check
L29:
  %t110 = getelementptr i8, ptr %t55, i64 764  ; Status default
  store i32 %t104, ptr %t110
  %t111 = getelementptr i8, ptr %t55, i64 0  ; Trace
  call void @llvm.memset.p0.i64(ptr %t112, i8 48, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t115 = icmp ne i32 1, 1
  br i1 %t115, label %L30, label %L31, !prof !0
L30:
  br label %L9  ; record component array default does not slide
L31:
  %t116 = getelementptr i8, ptr %t111, i64 0  ; Trace_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t116, ptr %t112, i64 32, i1 false)  ; Trace_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t117, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t120 = icmp ne i32 1, 1
  br i1 %t120, label %L32, label %L33, !prof !0
L32:
  br label %L9  ; record component array default does not slide
L33:
  %t121 = getelementptr i8, ptr %t111, i64 32  ; Span_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t121, ptr %t117, i64 16, i1 false)  ; Span_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t122, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t125 = icmp ne i32 1, 1
  br i1 %t125, label %L34, label %L35, !prof !0
L34:
  br label %L9  ; record component array default does not slide
L35:
  %t126 = getelementptr i8, ptr %t111, i64 48  ; Parent_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t126, ptr %t122, i64 16, i1 false)  ; Parent_Id default memcpy
  %t128 = getelementptr i8, ptr %t111, i64 64  ; Sampled default
  store i8 0, ptr %t128
  call void @llvm.memset.p0.i64(ptr %t129, i8 32, i64 64, i1 false)  ; aggregate components 0 .. 63
  %t132 = icmp ne i32 1, 1
  br i1 %t132, label %L36, label %L37, !prof !0
L36:
  br label %L9  ; record component array default does not slide
L37:
  %t133 = getelementptr i8, ptr %t111, i64 65  ; Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t133, ptr %t129, i64 64, i1 false)  ; Id default memcpy
  %t134 = add i32 0, 0
  %t137 = icmp sge i32 %t134, 0
  %t138 = icmp sle i32 %t134, 64
  %t139 = and i1 %t137, %t138
  br i1 %t139, label %L39, label %L38, !prof !1
L38:
  br label %L9  ; bound check
L39:
  %t140 = getelementptr i8, ptr %t111, i64 129  ; Id_Length default
  store i32 %t134, ptr %t140
  br label %L14
L14:
  %t155 = add nuw i64 %t53, 1
  store i64 %t155, ptr %t49
  %t156 = icmp ult i64 %t155, %t44
  br i1 %t156, label %L13, label %L15
L15:
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %t47, i32 0
  store i32 1, ptr %a1.first.addr.157
  %a1.last.addr.158 = getelementptr inbounds i32, ptr %t47, i32 1
  store i32 %t26, ptr %a1.last.addr.158
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data, ptr %t47, 1
  store {ptr, ptr} %fat.160, ptr %sparrow__open_telemetry__queue__ring_s0  ; assignment
  ; [sparrow-open_telemetry.adb:64:10]
  ; ASSIGN Head :=
  %t162 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t162, ptr %sparrow__open_telemetry__queue__head_s0  ; assignment
  ; [sparrow-open_telemetry.adb:65:10]
  ; ASSIGN Count :=
  %t164 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t164, ptr %sparrow__open_telemetry__queue__count_s0  ; assignment
  ; [sparrow-open_telemetry.adb:66:10]
  ; ASSIGN Batch_Length :=
  %t166 = load i32, ptr %batch_s12805
  store i32 %t166, ptr %sparrow__open_telemetry__queue__batch_length_s0  ; assignment
  ; [sparrow-open_telemetry.adb:67:10]
  ; ASSIGN Closing :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sparrow__open_telemetry__queue__closing_s0  ; assignment
  ; [sparrow-open_telemetry.adb:68:10]
  ; ASSIGN Flush_Wanted :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sparrow__open_telemetry__queue__flush_wanted_s0  ; assignment
  ; [sparrow-open_telemetry.adb:69:10]
  ; ASSIGN Sender_Gone :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sparrow__open_telemetry__queue__sender_gone_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Push
  ; [sparrow-open_telemetry.adb:72:7]
; ============================================================
define void @sparrow__open_telemetry__queue__push_s4011816281(ptr %__po, ptr nonnull readonly nocapture dereferenceable(768) %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1) {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  %item_s12806 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %accepted_s12807 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-open_telemetry.adb:73:10]
  ; ASSIGN Accepted :=
  %t6 = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %t7 = inttoptr i64 0 to ptr
  %t9 = extractvalue {ptr, ptr} %t6, 0
  %t8 = icmp ne ptr %t9, %t7
  %t10 = zext i1 %t8 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check44
Landthen_check44:
  br i1 %t11, label %Landthen_right42, label %Landthen_done43
Landthen_right42:
  %t12 = load i8, ptr %sparrow__open_telemetry__queue__closing_s0
  %t14 = icmp ne i8 %t12, 0
  %t15 = xor i1 %t14, 1
  %t13 = zext i1 %t15 to i8
  %t16 = icmp ne i8 %t13, 0
  br label %Landthen_merge45
Landthen_merge45:
  br label %Landthen_done43
Landthen_done43:
  %t17 = phi i1 [ false, %Landthen_check44 ], [ %t16, %Landthen_merge45 ]
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_check48
Landthen_check48:
  br i1 %t19, label %Landthen_right46, label %Landthen_done47
Landthen_right46:
  %t20 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t22 = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %a.data = extractvalue {ptr, ptr} %t22, 0
  %t24 = icmp eq ptr %a.data, null
  br i1 %t24, label %L49, label %L50, !prof !0
L49:
  br label %L51
L51:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; access-to-object attribute prefix is null
  unreachable
L50:
  %t21 = add i64 0, 2147483647  ; 'LENGTH (1)
  %t27 = sext i32 %t20 to i64
  %t26 = icmp slt i64 %t27, %t21
  %t28 = zext i1 %t26 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Landthen_merge52
Landthen_merge52:
  br label %Landthen_done47
Landthen_done47:
  %t30 = phi i1 [ false, %Landthen_check48 ], [ %t29, %Landthen_merge52 ]
  %t31 = zext i1 %t30 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t31, ptr %accepted_s12807  ; assignment
  ; [sparrow-open_telemetry.adb:74:10]
  ; IF statement
  ; -- evaluate condition
  %t33 = load i8, ptr %accepted_s12807
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L54, label %L55  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L54:
  ; [sparrow-open_telemetry.adb:75:13]
  ; ASSIGN indexed/slice :=
  %t35 = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %a.data.36 = extractvalue {ptr, ptr} %t35, 0
  %a.bounds = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t42 = icmp eq ptr %a.data.36, null
  br i1 %t42, label %L56, label %L57, !prof !0
L56:
  br label %L51  ; access check (null dereference)
L57:
  %t43 = load i32, ptr %sparrow__open_telemetry__queue__head_s0
  %t44 = add i32 0, 1
  %t46 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t43, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L58, label %L59, !prof !0
L58:
  br label %L51  ; arithmetic overflow
L59:
  %t49 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t47, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L60, label %L61, !prof !0
L60:
  br label %L51  ; arithmetic overflow
L61:
  %t55 = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %a.data.56 = extractvalue {ptr, ptr} %t55, 0
  %t57 = icmp eq ptr %a.data.56, null
  br i1 %t57, label %L62, label %L63, !prof !0
L62:
  br label %L51  ; access-to-object attribute prefix is null
L63:
  %t54 = add i64 0, 2147483647  ; 'LENGTH (1)
  %t59 = sext i32 %t52 to i64
  %t60 = icmp eq i64 %t54, 0
  br i1 %t60, label %L64, label %L65, !prof !0
L64:
  br label %L51  ; division by zero
L65:
  %t61 = icmp eq i64 %t54, -1
  %t62 = select i1 %t61, i64 1, i64 %t54
  %t58 = srem i64 %t59, %t62
  %t63 = icmp ne i64 %t58, 0
  %t64 = xor i64 %t58, %t62
  %t65 = icmp slt i64 %t64, 0
  %t66 = and i1 %t63, %t65
  %t67 = add i64 %t58, %t62
  %t68 = select i1 %t66, i64 %t67, i64 %t58
  %t69 = add i32 0, 1
  %t71 = sext i32 %t69 to i64
  %t72 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t68, i64 %t71)
  %t73 = extractvalue {i64, i1} %t72, 0
  %t74 = extractvalue {i64, i1} %t72, 1
  br i1 %t74, label %L66, label %L67, !prof !0
L66:
  br label %L51  ; arithmetic overflow
L67:
  %t75 = trunc i64 %t73 to i32
  %a.last = sext i32 %t75 to i64
  %t77 = sext i32 %a1.first to i64
  %t78 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t77  ; index - first
  %t80 = sub i64 %t78, %t77
  %t81 = add i64 %t80, 1
  %t82 = icmp slt i64 %t81, 1
  %index.room = select i1 %t82, i64 0, i64 %t81  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L68, label %L69, !prof !0
L68:
  br label %L51  ; index check failed
L69:
  %t85 = sext i32 %t75 to i64
  %t86 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t85, %t86  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [768 x i8], ptr %a.data.36, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %item_s12806, i64 768, i1 false)
  ; [sparrow-open_telemetry.adb:76:13]
  ; ASSIGN Count :=
  %t91 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t92 = add i32 0, 1
  %t94 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t91, i32 %t92)
  %t95 = extractvalue {i32, i1} %t94, 0
  %t96 = extractvalue {i32, i1} %t94, 1
  br i1 %t96, label %L70, label %L71, !prof !0
L70:
  br label %L51  ; arithmetic overflow
L71:
  %t100 = icmp sge i32 %t95, 0
  %t101 = icmp sle i32 %t95, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L73, label %L72, !prof !1
L72:
  br label %L51  ; bound check
L73:
  store i32 %t95, ptr %sparrow__open_telemetry__queue__count_s0  ; assignment
  br label %L53
L55:
  br label %L53
  ; -- END IF
L53:
  ret void
}


; ============================================================
; PROCEDURE Take
  ; [sparrow-open_telemetry.adb:80:7]
; ============================================================
define void @sparrow__open_telemetry__queue__take_s2619087939(ptr %__po, ptr nonnull noalias nocapture %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1) {
entry:
  %offset_s12810 = alloca i32  ; loop parameter
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  %into_s12808 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %taken_s12809 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-open_telemetry.adb:81:10]
  ; ASSIGN Taken :=
  %t8 = load {ptr, ptr}, ptr %into_s12808
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %t20 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t21 = trunc i64 %t19 to i32
  %t22 = icmp slt i32 %t21, %t20
  %t6 = select i1 %t22, i32 %t21, i32 %t20  ; 'MIN
  %t26 = icmp sge i32 %t6, 0
  %t27 = icmp sle i32 %t6, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L77, label %L76, !prof !1
L76:
  br label %L78
L78:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; bound check
  unreachable
L77:
  store i32 %t6, ptr %taken_s12809  ; assignment
  ; [sparrow-open_telemetry.adb:82:10]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t30 = add i32 0, 0
  %t31 = load i32, ptr %taken_s12809
  %t32 = add i32 0, 1
  %t34 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t31, i32 %t32)
  %t35 = extractvalue {i32, i1} %t34, 0
  %t36 = extractvalue {i32, i1} %t34, 1
  br i1 %t36, label %L79, label %L80, !prof !0
L79:
  br label %L78  ; arithmetic overflow
L80:
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t30, %t35
  br i1 %Offset.range.null, label %L84, label %L81, !prof !5  ; -> loop.exit / loop.init
L81:
  store i32 %t30, ptr %offset_s12810
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L82
L82:
  %t39 = load i32, ptr %offset_s12810
  ; [sparrow-open_telemetry.adb:83:13]
  ; ASSIGN indexed/slice :=
  %t40 = load {ptr, ptr}, ptr %into_s12808
  %a.data = extractvalue {ptr, ptr} %t40, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t48 = load {ptr, ptr}, ptr %into_s12808
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %t52 = load i32, ptr %offset_s12810
  %t54 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.51, i32 %t52)
  %t55 = extractvalue {i32, i1} %t54, 0
  %t56 = extractvalue {i32, i1} %t54, 1
  br i1 %t56, label %L85, label %L86, !prof !0
L85:
  br label %L78  ; arithmetic overflow
L86:
  %a.last = sext i32 %t55 to i64
  %t58 = sext i32 %a1.first.44 to i64
  %t59 = sext i32 %a1.last.46 to i64
  %index.offset = sub i64 %a.last, %t58  ; index - first
  %t61 = sub i64 %t59, %t58
  %t62 = add i64 %t61, 1
  %t63 = icmp slt i64 %t62, 1
  %index.room = select i1 %t63, i64 0, i64 %t62  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L87, label %L88, !prof !0
L87:
  br label %L78  ; index check failed
L88:
  %t66 = sext i32 %t55 to i64
  %t67 = sext i32 %a1.first.44 to i64
  %elt.offset = sub nsw i64 %t66, %t67  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [768 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  ; apply Ring (symbol)
  %t70 = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %a.data.71 = extractvalue {ptr, ptr} %t70, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %t77 = icmp eq ptr %a.data.71, null
  br i1 %t77, label %L89, label %L90, !prof !0
L89:
  br label %L78  ; access check (null dereference)
L90:
  %t78 = load i32, ptr %sparrow__open_telemetry__queue__head_s0
  %a.last.79 = sext i32 %t78 to i64
  %t80 = sext i32 %a1.first.74 to i64
  %t81 = sext i32 %a1.last.76 to i64
  %index.offset.82 = sub i64 %a.last.79, %t80  ; index - first
  %t83 = sub i64 %t81, %t80
  %t84 = add i64 %t83, 1
  %t85 = icmp slt i64 %t84, 1
  %index.room.86 = select i1 %t85, i64 0, i64 %t84  ; the elements
  %index.outside.87 = icmp uge i64 %index.offset.82, %index.room.86
  br i1 %index.outside.87, label %L91, label %L92, !prof !0
L91:
  br label %L78  ; index check failed
L92:
  %t88 = sext i32 %t78 to i64
  %t89 = sext i32 %a1.first.74 to i64
  %elt.offset.90 = sub nsw i64 %t88, %t89  ; index - A'FIRST
  %a.elt.addr.91 = getelementptr inbounds [768 x i8], ptr %a.data.71, i64 %elt.offset.90  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.91, i64 768, i1 false)
  ; [sparrow-open_telemetry.adb:84:13]
  ; ASSIGN Head :=
  %t93 = load i32, ptr %sparrow__open_telemetry__queue__head_s0
  %t95 = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %t97 = icmp eq ptr %a.data.96, null
  br i1 %t97, label %L93, label %L94, !prof !0
L93:
  br label %L78  ; access-to-object attribute prefix is null
L94:
  %t94 = add i64 0, 2147483647  ; 'LENGTH (1)
  %t99 = sext i32 %t93 to i64
  %t100 = icmp eq i64 %t94, 0
  br i1 %t100, label %L95, label %L96, !prof !0
L95:
  br label %L78  ; division by zero
L96:
  %t101 = icmp eq i64 %t94, -1
  %t102 = select i1 %t101, i64 1, i64 %t94
  %t98 = srem i64 %t99, %t102
  %t103 = icmp ne i64 %t98, 0
  %t104 = xor i64 %t98, %t102
  %t105 = icmp slt i64 %t104, 0
  %t106 = and i1 %t103, %t105
  %t107 = add i64 %t98, %t102
  %t108 = select i1 %t106, i64 %t107, i64 %t98
  %t109 = add i32 0, 1
  %t111 = sext i32 %t109 to i64
  %t112 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t108, i64 %t111)
  %t113 = extractvalue {i64, i1} %t112, 0
  %t114 = extractvalue {i64, i1} %t112, 1
  br i1 %t114, label %L97, label %L98, !prof !0
L97:
  br label %L78  ; arithmetic overflow
L98:
  %t118 = sext i32 1 to i64
  %t119 = sext i32 2147483647 to i64
  %t120 = icmp sge i64 %t113, %t118
  %t121 = icmp sle i64 %t113, %t119
  %t122 = and i1 %t120, %t121
  br i1 %t122, label %L100, label %L99, !prof !1
L99:
  br label %L78  ; bound check
L100:
  %t123 = trunc i64 %t113 to i32
  store i32 %t123, ptr %sparrow__open_telemetry__queue__head_s0  ; assignment
  br label %L83
L83:
  %Offset.at.last = icmp eq i32 %t39, %t35
  br i1 %Offset.at.last, label %L84, label %L101  ; -> loop.exit / loop.inc
L101:
  %t125 = add nsw i32 %t39, 1
  store i32 %t125, ptr %offset_s12810
  br label %L82
L84:
  ; [sparrow-open_telemetry.adb:86:10]
  ; ASSIGN Count :=
  %t126 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t127 = load i32, ptr %taken_s12809
  %t129 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t126, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L102, label %L103, !prof !0
L102:
  br label %L78  ; arithmetic overflow
L103:
  %t135 = icmp sge i32 %t130, 0
  %t136 = icmp sle i32 %t130, 2147483647
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L105, label %L104, !prof !1
L104:
  br label %L78  ; bound check
L105:
  store i32 %t130, ptr %sparrow__open_telemetry__queue__count_s0  ; assignment
  ret void
}


; Entry barrier of Wait_Work: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @sparrow__open_telemetry__queue__wait_work_s12796.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L108
L110:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L109
L108:
  %t9 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t10 = load i32, ptr %sparrow__open_telemetry__queue__batch_length_s0
  %t11 = icmp sge i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check114
Lorelse_check114:
  br i1 %t13, label %Lorelse_done113, label %Lorelse_right112
Lorelse_right112:
  %t14 = load i8, ptr %sparrow__open_telemetry__queue__closing_s0
  %t15 = icmp ne i8 %t14, 0
  br label %Lorelse_merge115
Lorelse_merge115:
  br label %Lorelse_done113
Lorelse_done113:
  %t16 = phi i1 [ true, %Lorelse_check114 ], [ %t15, %Lorelse_merge115 ]
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_check118
Lorelse_check118:
  br i1 %t18, label %Lorelse_done117, label %Lorelse_right116
Lorelse_right116:
  %t19 = load i8, ptr %sparrow__open_telemetry__queue__flush_wanted_s0
  %t20 = icmp ne i8 %t19, 0
  br label %Lorelse_merge119
Lorelse_merge119:
  br label %Lorelse_done117
Lorelse_done117:
  %t21 = phi i1 [ true, %Lorelse_check118 ], [ %t20, %Lorelse_merge119 ]
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  ret i1 %t23
L109:
  %t24 = call i64 @__ada_current_exception()
  store i64 %t24, ptr %__err
  ret i1 0  ; the service loop turns this into PROGRAM_ERROR
}


; Entry body of Wait_Work: the servicing thread runs it under the lock,
; exactly as a caller runs a monitor accept body
define internal ptr @sparrow__open_telemetry__queue__wait_work_s12796.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t7 = alloca ptr  ; requeued call, if any
  %t9 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  %t6 = getelementptr i8, ptr %__rv, i64 0
  store ptr null, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L123
L125:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L124
L123:
  ; [sparrow-open_telemetry.adb:89:7]
  ; BLOCK (anonymous)
  br label %L122
L124:
  %t11 = call i64 @__ada_current_exception()
  %t11_ep = getelementptr i8, ptr %t6, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t11, ptr %t11_ep  ; bridge exception to caller
  %t12 = call ptr @__ada_message_export()
  %t12_mp = getelementptr i8, ptr %t6, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t12, ptr %t12_mp  ; and its message
  ret ptr null  ; the caller raises it from the record
L122:
  %t13 = load ptr, ptr %t7  ; requeued?
  ret ptr %t13
}


; ============================================================
; PROCEDURE Want_Flush
  ; [sparrow-open_telemetry.adb:93:7]
; ============================================================
define void @sparrow__open_telemetry__queue__want_flush_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  ; [sparrow-open_telemetry.adb:94:10]
  ; ASSIGN Flush_Wanted :=
  %t6 = load i8, ptr %sparrow__open_telemetry__queue__sender_gone_s0
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t7, ptr %sparrow__open_telemetry__queue__flush_wanted_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Done_Sending
  ; [sparrow-open_telemetry.adb:97:7]
; ============================================================
define void @sparrow__open_telemetry__queue__done_sending_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  ; [sparrow-open_telemetry.adb:98:10]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t7 = add i32 0, 0
  %t8 = icmp eq i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-open_telemetry.adb:99:13]
  ; ASSIGN Flush_Wanted :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sparrow__open_telemetry__queue__flush_wanted_s0  ; assignment
  br label %L131
L133:
  br label %L131
  ; -- END IF
L131:
  ret void
}


; Entry barrier of Wait_Flushed: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @sparrow__open_telemetry__queue__wait_flushed_s12799.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L136
L138:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L137
L136:
  %t9 = load i8, ptr %sparrow__open_telemetry__queue__flush_wanted_s0
  %t11 = icmp ne i8 %t9, 0
  %t12 = xor i1 %t11, 1
  %t10 = zext i1 %t12 to i8
  %t13 = icmp ne i8 %t10, 0
  ret i1 %t13
L137:
  %t14 = call i64 @__ada_current_exception()
  store i64 %t14, ptr %__err
  ret i1 0  ; the service loop turns this into PROGRAM_ERROR
}


; Entry body of Wait_Flushed: the servicing thread runs it under the lock,
; exactly as a caller runs a monitor accept body
define internal ptr @sparrow__open_telemetry__queue__wait_flushed_s12799.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t7 = alloca ptr  ; requeued call, if any
  %t9 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  %t6 = getelementptr i8, ptr %__rv, i64 0
  store ptr null, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L143
L145:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L144
L143:
  ; [sparrow-open_telemetry.adb:103:7]
  ; BLOCK (anonymous)
  br label %L142
L144:
  %t11 = call i64 @__ada_current_exception()
  %t11_ep = getelementptr i8, ptr %t6, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t11, ptr %t11_ep  ; bridge exception to caller
  %t12 = call ptr @__ada_message_export()
  %t12_mp = getelementptr i8, ptr %t6, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t12, ptr %t12_mp  ; and its message
  ret ptr null  ; the caller raises it from the record
L142:
  %t13 = load ptr, ptr %t7  ; requeued?
  ret ptr %t13
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-open_telemetry.adb:107:7]
; ============================================================
define void @sparrow__open_telemetry__queue__close_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  ; [sparrow-open_telemetry.adb:108:10]
  ; ASSIGN Closing :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %sparrow__open_telemetry__queue__closing_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Sender_Ended
  ; [sparrow-open_telemetry.adb:111:7]
; ============================================================
define void @sparrow__open_telemetry__queue__sender_ended_s3825267641(ptr %__po) {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  ; [sparrow-open_telemetry.adb:112:10]
  ; ASSIGN Sender_Gone :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %sparrow__open_telemetry__queue__sender_gone_s0  ; assignment
  ; [sparrow-open_telemetry.adb:113:10]
  ; ASSIGN Flush_Wanted :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sparrow__open_telemetry__queue__flush_wanted_s0  ; assignment
  ; [sparrow-open_telemetry.adb:114:10]
  ; ASSIGN Count :=
  %t10 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t10, ptr %sparrow__open_telemetry__queue__count_s0  ; assignment
  ; [sparrow-open_telemetry.adb:115:10]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %sparrow__open_telemetry__queue__ring_s0
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t15 = icmp eq ptr %a.data, null
  br i1 %t15, label %L151, label %L152
L152:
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
  %t27 = icmp slt i64 %t26, 0
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = mul i64 %t28, 768  ; * element size
  %t30 = add i64 %t29, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__open_telemetry__span_array_access, ptr %a.bounds, i64 %t30)
  br label %L151
L151:
  store {ptr, ptr} zeroinitializer, ptr %sparrow__open_telemetry__queue__ring_s0
  ret void
}


; ============================================================
; FUNCTION Finished
  ; [sparrow-open_telemetry.adb:118:7]
; ============================================================
define i8 @sparrow__open_telemetry__queue__finished_s2215151940(ptr %__po) inlinehint nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %sparrow__open_telemetry__queue__ring_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %sparrow__open_telemetry__queue__head_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %sparrow__open_telemetry__queue__count_s0 = getelementptr i8, ptr %__po, i64 68  ; protected component
  %sparrow__open_telemetry__queue__batch_length_s0 = getelementptr i8, ptr %__po, i64 72  ; protected component
  %sparrow__open_telemetry__queue__closing_s0 = getelementptr i8, ptr %__po, i64 76  ; protected component
  %sparrow__open_telemetry__queue__flush_wanted_s0 = getelementptr i8, ptr %__po, i64 77  ; protected component
  %sparrow__open_telemetry__queue__sender_gone_s0 = getelementptr i8, ptr %__po, i64 78  ; protected component
  ; [sparrow-open_telemetry.adb:118:52]
  ; RETURN from Finished
  %t6 = load i8, ptr %sparrow__open_telemetry__queue__closing_s0
  %t7 = icmp ne i8 %t6, 0
  br label %Landthen_check157
Landthen_check157:
  br i1 %t7, label %Landthen_right155, label %Landthen_done156
Landthen_right155:
  %t8 = load i32, ptr %sparrow__open_telemetry__queue__count_s0
  %t9 = add i32 0, 0
  %t10 = icmp eq i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_merge158
Landthen_merge158:
  br label %Landthen_done156
Landthen_done156:
  %t13 = phi i1 [ false, %Landthen_check157 ], [ %t12, %Landthen_merge158 ]
  %t14 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t14
}


; ============================================================
; PROCEDURE Enqueue
  ; [sparrow-open_telemetry.adb:122:4]
; ============================================================
define void @sparrow__open_telemetry__enqueue_s3734746384(ptr nonnull readonly dereferenceable(768) %p0) personality ptr @__ada_personality {
entry:
  %accepted_s12813 = alloca i8, align 4
  %t7 = alloca i8  ; copy-in/copy-out temp
  %t15 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L160, label %L159, !prof !1  ; stack extent probe
L159:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L160
L160:
  %item_s12812 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-open_telemetry.adb:123:7]
  ; VAR Accepted : i8
  ; [sparrow-open_telemetry.adb:125:7]
  ; CALL Push
  ; apply Push (procedure)
  %t8 = load i8, ptr %accepted_s12813
  store i8 %t8, ptr %t7  ; copy-in
  %t9 = load i1, ptr @sparrow__open_telemetry__queue__push_s4011816281.elab  ; access-before-elaboration flag of Push
  br i1 %t9, label %L162, label %L161, !prof !1
L161:
  br label %L163
L163:
  %t10 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t10)  ; subprogram body not yet elaborated
  unreachable
L162:
  %t12 = add i32 0, 0  ; static level
  %t13 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t12, ptr %t13 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t14 = call ptr @__ada_master_current()
  store ptr %t14, ptr %t15
  br label %L165
L167:
  %t16 = load ptr, ptr %t15
  call void @__ada_master_unwind(ptr %t16)
  br label %L166
L165:
  invoke void @sparrow__open_telemetry__queue__push_s4011816281(ptr @sparrow__open_telemetry__queue, ptr %item_s12812, ptr %t7)
          to label %L169 unwind label %L168
L169:
  %t17 = load i8, ptr %t7  ; copy-out
  %t20 = sext i8 %t17 to i32
  %t21 = icmp sge i32 %t20, 0
  %t22 = icmp sle i32 %t20, 1
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L171, label %L170, !prof !1
L170:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; bound check
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L167
L171:
  store i8 %t17, ptr %accepted_s12813  ; OUT param copy-back
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L164
L168:
  %t27 = landingpad { ptr, i32 }
          cleanup
  br label %L167
L166:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  call void @__ada_reraise()
  unreachable
L164:
  ; [sparrow-open_telemetry.adb:126:7]
  ; IF statement
  ; -- evaluate condition
  %t28 = load i8, ptr %accepted_s12813
  %t30 = icmp ne i8 %t28, 0
  %t31 = xor i1 %t30, 1
  %t29 = zext i1 %t31 to i8
  %t32 = icmp ne i8 %t29, 0
  br i1 %t32, label %L173, label %L174  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L173:
  ; [sparrow-open_telemetry.adb:127:10]
  ; CALL Add
  ; apply Add (procedure)
  %t34 = add i32 0, 1
  call void @sparrow__metrics__add_s3350884508(ptr @sparrow__open_telemetry__dropped_full, i32 %t34)
  br label %L172
L174:
  br label %L172
  ; -- END IF
L172:
  ret void
}


; ============================================================
; FUNCTION Image
  ; [sparrow-open_telemetry.adb:134:4]
; ============================================================
define {ptr, ptr} @sparrow__open_telemetry__image_s3903280918(i64 %p0) {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L176, label %L175, !prof !1  ; stack extent probe
L175:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L176
L176:
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec1(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 1 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec1(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec2(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 2 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec2(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec3(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 3 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec3(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec4(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 4 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec4(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec5(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 5 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec5(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec6(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 6 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec6(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec7(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 7 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec7(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec8(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; recursion copy 8 of 8: Image
define internal {ptr, ptr} @sparrow__open_telemetry__image_s3903280918.rec8(i64 %p0) alwaysinline {
entry:
  %value_s12815 = alloca i64
  %text_s12816 = alloca {ptr, ptr}
  %t8 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12815
  ; [sparrow-open_telemetry.adb:135:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i64, ptr %value_s12815
  ; bound check omitted: the operands confine the value to Long
  %t7 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918(i64 %t6)
  store i8 %t5, ptr %t8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %a.data.22 = extractvalue {ptr, ptr} %t7, 0
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = sext i32 %a1.first.19 to i64
  %t30 = sext i32 %a1.last.21 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = add i64 %t28, %t34
  %t37 = sext i32 1 to i64
  %t38 = add i64 %t37, %t35
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = icmp ne i64 %t35, 0
  %t42 = sext i32 2147483647 to i64
  %t43 = icmp sgt i64 %t39, %t42
  %t44 = and i1 %t43, %t40  ; upper-bound check (non-null result)
  br i1 %t44, label %L177, label %L178, !prof !0
L177:
  br label %L179
L179:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; catenation result upper bound exceeds index subtype
  unreachable
L178:
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %a.block.bytes  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L181, label %L180, !prof !1  ; stack extent probe
L180:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L181
L181:
  %t52 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t52)
  %a.data.53 = getelementptr i8, ptr %t52, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.53, ptr %a.data, i64 %t28, i1 false)
  %t54 = getelementptr i8, ptr %a.data.53, i64 %t28
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr %a.data.22, i64 %t34, i1 false)
  %t55 = trunc i64 %t39 to i32
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %t52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %t52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.53, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %t52, 1
  store {ptr, ptr} %fat.59, ptr %text_s12816  ; the object IS the result
  ; [sparrow-open_telemetry.adb:137:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t60 = load {ptr, ptr}, ptr %text_s12816
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t68 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %t72 = add i32 0, 1
  %t74 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.71, i32 %t72)
  %t75 = extractvalue {i32, i1} %t74, 0
  %t76 = extractvalue {i32, i1} %t74, 1
  br i1 %t76, label %L182, label %L183, !prof !0
L182:
  br label %L179  ; arithmetic overflow
L183:
  %t78 = load {ptr, ptr}, ptr %text_s12816
  %a.bounds.79 = extractvalue {ptr, ptr} %t78, 1
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = icmp slt i32 %t75, %a1.first.64
  %t83 = icmp sgt i32 %t75, %a1.last.66
  %t84 = or i1 %t82, %t83
  %t85 = icmp slt i32 %a1.last.81, %a1.first.64
  %t86 = or i1 %t84, %t85
  %t87 = icmp sgt i32 %a1.last.81, %a1.last.66
  %t88 = or i1 %t86, %t87
  %t89 = icmp sle i32 %t75, %a1.last.81
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L184, label %L185, !prof !0
L184:
  br label %L179  ; slice bound outside array
L185:
  %t91 = sub i32 %t75, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.61, i32 %t91  ; &A (slice'FIRST)
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t75, ptr %a1.first.addr.94
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.81, ptr %a1.last.addr.95
  %fat.data.96 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.97 = insertvalue {ptr, ptr} %fat.data.96, ptr %a.bounds.slot, 1
  %a.data.98 = extractvalue {ptr, ptr} %fat.97, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.97, 1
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
  %t110 = mul i64 %t109, 1
  %a.block.bytes.111 = add i64 %t110, 8  ; bounds and elements together
  %a.bounds.112 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.111)
  %a.data.113 = getelementptr i8, ptr %a.bounds.112, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.112, ptr %a.bounds.99, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.113, ptr %a.data.98, i64 %t110, i1 false)
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.112, 1
  ret {ptr, ptr} %fat.115
}


; ============================================================
; PROCEDURE Attribute
  ; [sparrow-open_telemetry.adb:140:4]
; ============================================================
define void @sparrow__open_telemetry__attribute_s3614597685(ptr nonnull noalias dereferenceable(203) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %__level, i32 %__level_p0) {
entry:
  %json_s12818.level = alloca i32  ; the actual's accessibility level
  %name_s12819 = alloca {ptr, ptr}
  %text_s12820 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L187, label %L186, !prof !1  ; stack extent probe
L186:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L187
L187:
  store i32 %__level_p0, ptr %json_s12818.level  ; the level the caller passed
  %json_s12818 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12819
  store {ptr, ptr} %p2, ptr %text_s12820
  ; [sparrow-open_telemetry.adb:141:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t6 = add i32 %__level, 0  ; the master in hand
  %t7 = add i32 %t6, 1  ; the callee's activation level
  %t8 = load i32, ptr %json_s12818.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12818, i32 %t7, i32 %t8)
  ; [sparrow-open_telemetry.adb:142:7]
  ; CALL Member
  ; apply Member (procedure)
  %t10 = getelementptr [3 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  ; apply Str_UTF8 (type conversion)
  %t13 = load {ptr, ptr}, ptr %name_s12819
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = icmp sle i32 %a1.first, %a1.last
  %t22 = icmp slt i32 %a1.first, 1
  %t23 = icmp sgt i32 %a1.first, 2147483647
  %t24 = or i1 %t22, %t23  ; low bound outside index subtype
  %t25 = icmp slt i32 %a1.last, 1
  %t26 = icmp sgt i32 %a1.last, 2147483647
  %t27 = or i1 %t25, %t26  ; high bound outside index subtype
  %t28 = or i1 %t24, %t27
  %t29 = and i1 %t21, %t28  ; non-null dim bound outside index subtype
  br i1 %t29, label %L188, label %L189, !prof !0
L188:
  br label %L190
L190:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; array bound outside target index subtype
  unreachable
L189:
  %t31 = add i32 %__level, 0  ; the master in hand
  %t32 = add i32 %t31, 1  ; the callee's activation level
  %t33 = load i32, ptr %json_s12818.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12818, {ptr, ptr} %fat, {ptr, ptr} %t13, i32 %t32, i32 %t33)
  ; [sparrow-open_telemetry.adb:143:7]
  ; CALL Key
  ; apply Key (procedure)
  %t35 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd3, 1
  %t38 = add i32 %__level, 0  ; the master in hand
  %t39 = add i32 %t38, 1  ; the callee's activation level
  %t40 = load i32, ptr %json_s12818.level  ; the level it carries
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12818, {ptr, ptr} %fat.37, i32 %t39, i32 %t40)
  ; [sparrow-open_telemetry.adb:144:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t42 = add i32 %__level, 0  ; the master in hand
  %t43 = add i32 %t42, 1  ; the callee's activation level
  %t44 = load i32, ptr %json_s12818.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12818, i32 %t43, i32 %t44)
  ; [sparrow-open_telemetry.adb:145:7]
  ; CALL Member
  ; apply Member (procedure)
  %t46 = getelementptr [11 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.47 = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat.48 = insertvalue {ptr, ptr} %fat.data.47, ptr @.bnd4, 1
  ; apply Str_UTF8 (type conversion)
  %t49 = load {ptr, ptr}, ptr %text_s12820
  %a.bounds.50 = extractvalue {ptr, ptr} %t49, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %t57 = icmp sle i32 %a1.first.52, %a1.last.54
  %t58 = icmp slt i32 %a1.first.52, 1
  %t59 = icmp sgt i32 %a1.first.52, 2147483647
  %t60 = or i1 %t58, %t59  ; low bound outside index subtype
  %t61 = icmp slt i32 %a1.last.54, 1
  %t62 = icmp sgt i32 %a1.last.54, 2147483647
  %t63 = or i1 %t61, %t62  ; high bound outside index subtype
  %t64 = or i1 %t60, %t63
  %t65 = and i1 %t57, %t64  ; non-null dim bound outside index subtype
  br i1 %t65, label %L191, label %L192, !prof !0
L191:
  br label %L190  ; array bound outside target index subtype
L192:
  %t66 = add i32 %__level, 0  ; the master in hand
  %t67 = add i32 %t66, 1  ; the callee's activation level
  %t68 = load i32, ptr %json_s12818.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12818, {ptr, ptr} %fat.48, {ptr, ptr} %t49, i32 %t67, i32 %t68)
  ; [sparrow-open_telemetry.adb:146:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t70 = add i32 %__level, 0  ; the master in hand
  %t71 = add i32 %t70, 1  ; the callee's activation level
  %t72 = load i32, ptr %json_s12818.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12818, i32 %t71, i32 %t72)
  ; [sparrow-open_telemetry.adb:147:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t74 = add i32 %__level, 0  ; the master in hand
  %t75 = add i32 %t74, 1  ; the callee's activation level
  %t76 = load i32, ptr %json_s12818.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12818, i32 %t75, i32 %t76)
  ret void
}


; ============================================================
; PROCEDURE Attribute
  ; [sparrow-open_telemetry.adb:150:4]
; ============================================================
define void @sparrow__open_telemetry__attribute_s3561130044(ptr nonnull noalias dereferenceable(203) %p0, {ptr, ptr} %p1, i64 %p2, i32 %__level, i32 %__level_p0) {
entry:
  %json_s12822.level = alloca i32  ; the actual's accessibility level
  %name_s12823 = alloca {ptr, ptr}
  %number_s12824 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L194, label %L193, !prof !1  ; stack extent probe
L193:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L194
L194:
  store i32 %__level_p0, ptr %json_s12822.level  ; the level the caller passed
  %json_s12822 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12823
  store i64 %p2, ptr %number_s12824
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-open_telemetry.adb:151:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t8 = add i32 %__level, 0  ; the master in hand
  %t9 = add i32 %t8, 1  ; the callee's activation level
  %t10 = load i32, ptr %json_s12822.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12822, i32 %t9, i32 %t10)
  ; [sparrow-open_telemetry.adb:152:7]
  ; CALL Member
  ; apply Member (procedure)
  %t12 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  ; apply Str_UTF8 (type conversion)
  %t15 = load {ptr, ptr}, ptr %name_s12823
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = icmp sle i32 %a1.first, %a1.last
  %t24 = icmp slt i32 %a1.first, 1
  %t25 = icmp sgt i32 %a1.first, 2147483647
  %t26 = or i1 %t24, %t25  ; low bound outside index subtype
  %t27 = icmp slt i32 %a1.last, 1
  %t28 = icmp sgt i32 %a1.last, 2147483647
  %t29 = or i1 %t27, %t28  ; high bound outside index subtype
  %t30 = or i1 %t26, %t29
  %t31 = and i1 %t23, %t30  ; non-null dim bound outside index subtype
  br i1 %t31, label %L195, label %L196, !prof !0
L195:
  br label %L197
L197:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; array bound outside target index subtype
  unreachable
L196:
  %t33 = add i32 %__level, 0  ; the master in hand
  %t34 = add i32 %t33, 1  ; the callee's activation level
  %t35 = load i32, ptr %json_s12822.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12822, {ptr, ptr} %fat, {ptr, ptr} %t15, i32 %t34, i32 %t35)
  ; [sparrow-open_telemetry.adb:153:7]
  ; CALL Key
  ; apply Key (procedure)
  %t37 = getelementptr [5 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.38 = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat.39 = insertvalue {ptr, ptr} %fat.data.38, ptr @.bnd6, 1
  %t40 = add i32 %__level, 0  ; the master in hand
  %t41 = add i32 %t40, 1  ; the callee's activation level
  %t42 = load i32, ptr %json_s12822.level  ; the level it carries
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12822, {ptr, ptr} %fat.39, i32 %t41, i32 %t42)
  ; [sparrow-open_telemetry.adb:154:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t44 = add i32 %__level, 0  ; the master in hand
  %t45 = add i32 %t44, 1  ; the callee's activation level
  %t46 = load i32, ptr %json_s12822.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12822, i32 %t45, i32 %t46)
  ; [sparrow-open_telemetry.adb:155:7]
  ; CALL Member
  ; apply Member (procedure)
  %t48 = getelementptr [8 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd7, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Image (function)
  %t51 = load i64, ptr %number_s12824
  %t52 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918(i64 %t51)
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t60 = icmp sle i32 %a1.first.55, %a1.last.57
  %t61 = icmp slt i32 %a1.first.55, 1
  %t62 = icmp sgt i32 %a1.first.55, 2147483647
  %t63 = or i1 %t61, %t62  ; low bound outside index subtype
  %t64 = icmp slt i32 %a1.last.57, 1
  %t65 = icmp sgt i32 %a1.last.57, 2147483647
  %t66 = or i1 %t64, %t65  ; high bound outside index subtype
  %t67 = or i1 %t63, %t66
  %t68 = and i1 %t60, %t67  ; non-null dim bound outside index subtype
  br i1 %t68, label %L198, label %L199, !prof !0
L198:
  br label %L197  ; array bound outside target index subtype
L199:
  %t69 = add i32 %__level, 0  ; the master in hand
  %t70 = add i32 %t69, 1  ; the callee's activation level
  %t71 = load i32, ptr %json_s12822.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12822, {ptr, ptr} %fat.50, {ptr, ptr} %t52, i32 %t70, i32 %t71)
  ; [sparrow-open_telemetry.adb:156:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t73 = add i32 %__level, 0  ; the master in hand
  %t74 = add i32 %t73, 1  ; the callee's activation level
  %t75 = load i32, ptr %json_s12822.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12822, i32 %t74, i32 %t75)
  ; [sparrow-open_telemetry.adb:157:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t77 = add i32 %__level, 0  ; the master in hand
  %t78 = add i32 %t77, 1  ; the callee's activation level
  %t79 = load i32, ptr %json_s12822.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12822, i32 %t78, i32 %t79)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Write_Span
  ; [sparrow-open_telemetry.adb:160:4]
; ============================================================
define void @sparrow__open_telemetry__write_span_s3682499208(ptr nonnull noalias dereferenceable(203) %p0, ptr nonnull readonly dereferenceable(768) %p1, i32 %__level, i32 %__level_p0) {
entry:
  %json_s12826.level = alloca i32  ; the actual's accessibility level
  %ss.mark = alloca { ptr, i64, i64 }
  %parent_s12828 = alloca {ptr, ptr}
  %t100 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t148 = alloca i1  ; whether the elements agree
  %a.bounds.slot.203 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.361 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.392 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L201, label %L200, !prof !1  ; stack extent probe
L200:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L201
L201:
  store i32 %__level_p0, ptr %json_s12826.level  ; the level the caller passed
  %json_s12826 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12827 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-open_telemetry.adb:161:7]
  ; CONST Parent : {ptr, ptr}
  ; apply Parent_Id (function)
  %t8 = getelementptr i8, ptr %item_s12827, i64 0  ; field
  %t9 = call {ptr, ptr} @sparrow__http__log__parent_id_s2508887327(ptr %t8)
  store {ptr, ptr} %t9, ptr %parent_s12828  ; the object IS the result
  ; [sparrow-open_telemetry.adb:163:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t11 = add i32 %__level, 0  ; the master in hand
  %t12 = add i32 %t11, 1  ; the callee's activation level
  %t13 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12826, i32 %t12, i32 %t13)
  ; [sparrow-open_telemetry.adb:164:7]
  ; CALL Member
  ; apply Member (procedure)
  %t15 = getelementptr [7 x i8], ptr @.str7, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd8, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Trace_Id (function)
  %t19 = getelementptr i8, ptr %item_s12827, i64 0  ; field
  %t20 = call {ptr, ptr} @sparrow__http__log__trace_id_s2508887327(ptr %t19)
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t28 = icmp sle i32 %a1.first, %a1.last
  %t29 = icmp slt i32 %a1.first, 1
  %t30 = icmp sgt i32 %a1.first, 2147483647
  %t31 = or i1 %t29, %t30  ; low bound outside index subtype
  %t32 = icmp slt i32 %a1.last, 1
  %t33 = icmp sgt i32 %a1.last, 2147483647
  %t34 = or i1 %t32, %t33  ; high bound outside index subtype
  %t35 = or i1 %t31, %t34
  %t36 = and i1 %t28, %t35  ; non-null dim bound outside index subtype
  br i1 %t36, label %L202, label %L203, !prof !0
L202:
  br label %L204
L204:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; array bound outside target index subtype
  unreachable
L203:
  %t38 = add i32 %__level, 0  ; the master in hand
  %t39 = add i32 %t38, 1  ; the callee's activation level
  %t40 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12826, {ptr, ptr} %fat, {ptr, ptr} %t20, i32 %t39, i32 %t40)
  ; [sparrow-open_telemetry.adb:165:7]
  ; CALL Member
  ; apply Member (procedure)
  %t42 = getelementptr [6 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.43 = insertvalue {ptr, ptr} undef, ptr %t42, 0
  %fat.44 = insertvalue {ptr, ptr} %fat.data.43, ptr @.bnd9, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Span_Id (function)
  %t46 = getelementptr i8, ptr %item_s12827, i64 0  ; field
  %t47 = call {ptr, ptr} @sparrow__http__log__span_id_s2508887327(ptr %t46)
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t55 = icmp sle i32 %a1.first.50, %a1.last.52
  %t56 = icmp slt i32 %a1.first.50, 1
  %t57 = icmp sgt i32 %a1.first.50, 2147483647
  %t58 = or i1 %t56, %t57  ; low bound outside index subtype
  %t59 = icmp slt i32 %a1.last.52, 1
  %t60 = icmp sgt i32 %a1.last.52, 2147483647
  %t61 = or i1 %t59, %t60  ; high bound outside index subtype
  %t62 = or i1 %t58, %t61
  %t63 = and i1 %t55, %t62  ; non-null dim bound outside index subtype
  br i1 %t63, label %L205, label %L206, !prof !0
L205:
  br label %L204  ; array bound outside target index subtype
L206:
  %t64 = add i32 %__level, 0  ; the master in hand
  %t65 = add i32 %t64, 1  ; the callee's activation level
  %t66 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12826, {ptr, ptr} %fat.44, {ptr, ptr} %t47, i32 %t65, i32 %t66)
  ; [sparrow-open_telemetry.adb:166:7]
  ; IF statement
  ; -- evaluate condition
  %t67 = load {ptr, ptr}, ptr %parent_s12828
  %t69 = load {ptr, ptr}, ptr %parent_s12828
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %t74 = load {ptr, ptr}, ptr %parent_s12828
  %a.bounds.75 = extractvalue {ptr, ptr} %t74, 1
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t78 = sext i32 %a1.first.72 to i64
  %t79 = sext i32 %a1.last.77 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = mul i64 %t83, 1
  %t85 = icmp slt i64 %t84, 0
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = icmp ugt i64 %t86, 2147483647
  br i1 %t87, label %L208, label %L209, !prof !0
L208:
  br label %L210
L210:
  %t88 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t88)  ; aggregate size exceeds INTEGER range
  unreachable
L209:
  %stack.now.89 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.90 = ptrtoint ptr %stack.now.89 to i64
  %frame.reaches = sub i64 %stack.now.addr.90, %t86  ; where this frame reaches
  %stack.floor.92 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.93 = icmp ugt i64 %frame.reaches, %stack.floor.92
  br i1 %stack.fits.93, label %L212, label %L211, !prof !1  ; stack extent probe
L211:
  call void @__ada_stack_check(i64 %t86)  ; storage exhaustion check
  br label %L212
L212:
  %t94 = alloca i8, i64 %t86, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t94)
  %t95 = icmp sgt i32 %a1.first.72, %a1.last.77
  br i1 %t95, label %L213, label %L214
L214:
  %t96 = icmp slt i32 %a1.first.72, 1
  br i1 %t96, label %L217, label %L215, !prof !0
L215:
  %t97 = icmp sgt i32 %a1.first.72, 2147483647
  br i1 %t97, label %L217, label %L216, !prof !0
L217:
  br label %L204  ; aggregate index subtype check
L216:
  %t98 = icmp slt i32 %a1.last.77, 1
  br i1 %t98, label %L220, label %L218, !prof !0
L218:
  %t99 = icmp sgt i32 %a1.last.77, 2147483647
  br i1 %t99, label %L220, label %L219, !prof !0
L220:
  br label %L204  ; aggregate index subtype check
L219:
  br label %L213
L213:
  %t101 = icmp sgt i32 %a1.first.72, %a1.last.77
  br i1 %t101, label %L224, label %L221, !prof !5  ; -> loop.exit / loop.init
L221:
  store i32 %a1.first.72, ptr %t100
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L222
L222:
  %t103 = load i32, ptr %t100
  %t104 = sub i32 %t103, %a1.first.72
  %t105 = add i8 0, 48
  %t108 = zext i8 %t105 to i32
  %t109 = icmp sge i32 %t108, 0
  %t110 = icmp sle i32 %t108, 255
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L226, label %L225, !prof !1
L225:
  br label %L204  ; bound check
L226:
  %t112 = getelementptr i8, ptr %t94, i32 %t104
  store i8 %t105, ptr %t112
  br label %L223
L223:
  %t113 = icmp eq i32 %t103, %a1.last.77
  br i1 %t113, label %L224, label %L227  ; -> loop.exit / loop.inc
L227:
  %t114 = add nsw i32 %t103, 1
  store i32 %t114, ptr %t100
  br label %L222
L224:
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.72, ptr %a1.first.addr.116
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.77, ptr %a1.last.addr.117
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr %a.bounds.slot, 1
  %a.bounds.120 = extractvalue {ptr, ptr} %t67, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %t125 = sext i32 %a1.first.122 to i64
  %t126 = sext i32 %a1.last.124 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %a.bounds.131 = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.131, i32 0
  %a1.first.133 = load i32, ptr %a1.first.addr.132
  %a1.last.addr.134 = getelementptr inbounds i32, ptr %a.bounds.131, i32 1
  %a1.last.135 = load i32, ptr %a1.last.addr.134
  %t136 = sext i32 %a1.first.133 to i64
  %t137 = sext i32 %a1.last.135 to i64
  %t138 = sub i64 %t137, %t136
  %t139 = add i64 %t138, 1
  %t140 = icmp sgt i64 %t136, %t137
  %t141 = select i1 %t140, i64 0, i64 %t139
  %t142 = icmp eq i64 %t130, %t141
  %a.data = extractvalue {ptr, ptr} %t67, 0
  %a.data.144 = extractvalue {ptr, ptr} %fat.119, 0
  %t145 = icmp eq i64 %t130, 0
  %t146 = icmp eq i64 %t141, 0
  %t147 = and i1 %t145, %t146
  store i1 %t142, ptr %t148
  br i1 %t142, label %L228, label %L229
L228:
  %t149 = call i32 @memcmp (ptr %a.data, ptr %a.data.144, i64 %t130)
  %t150 = icmp eq i32 %t149, 0
  store i1 %t150, ptr %t148
  br label %L229
L229:
  %t151 = load i1, ptr %t148
  %t152 = or i1 %t147, %t151
  %t153 = xor i1 %t152, 1
  %t154 = zext i1 %t153 to i8
  %t155 = icmp ne i8 %t154, 0
  br i1 %t155, label %L230, label %L231  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L230:
  ; [sparrow-open_telemetry.adb:167:10]
  ; CALL Member
  ; apply Member (procedure)
  %t157 = getelementptr [12 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.158 = insertvalue {ptr, ptr} undef, ptr %t157, 0
  %fat.159 = insertvalue {ptr, ptr} %fat.data.158, ptr @.bnd10, 1
  ; apply Str_UTF8 (type conversion)
  %t160 = load {ptr, ptr}, ptr %parent_s12828
  %a.bounds.161 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %t168 = icmp sle i32 %a1.first.163, %a1.last.165
  %t169 = icmp slt i32 %a1.first.163, 1
  %t170 = icmp sgt i32 %a1.first.163, 2147483647
  %t171 = or i1 %t169, %t170  ; low bound outside index subtype
  %t172 = icmp slt i32 %a1.last.165, 1
  %t173 = icmp sgt i32 %a1.last.165, 2147483647
  %t174 = or i1 %t172, %t173  ; high bound outside index subtype
  %t175 = or i1 %t171, %t174
  %t176 = and i1 %t168, %t175  ; non-null dim bound outside index subtype
  br i1 %t176, label %L232, label %L233, !prof !0
L232:
  br label %L204  ; array bound outside target index subtype
L233:
  %t177 = add i32 %__level, 0  ; the master in hand
  %t178 = add i32 %t177, 1  ; the callee's activation level
  %t179 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12826, {ptr, ptr} %fat.159, {ptr, ptr} %t160, i32 %t178, i32 %t179)
  br label %L207
L231:
  br label %L207
  ; -- END IF
L207:
  ; [sparrow-open_telemetry.adb:169:7]
  ; CALL Member
  ; apply Member (procedure)
  %t181 = getelementptr [4 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.182 = insertvalue {ptr, ptr} undef, ptr %t181, 0
  %fat.183 = insertvalue {ptr, ptr} %fat.data.182, ptr @.bnd11, 1
  ; apply Str_UTF8 (type conversion)
  %t185 = getelementptr i8, ptr %item_s12827, i64 134  ; field
  %t186 = add i32 0, 1
  %t188 = getelementptr i8, ptr %item_s12827, i64 334  ; field
  %t189 = load i32, ptr %t188  ; .Name_Length
  %t192 = icmp slt i32 %t186, 1
  %t193 = icmp sgt i32 %t186, 200
  %t194 = or i1 %t192, %t193
  %t195 = icmp slt i32 %t189, 1
  %t196 = or i1 %t194, %t195
  %t197 = icmp sgt i32 %t189, 200
  %t198 = or i1 %t196, %t197
  %t199 = icmp sle i32 %t186, %t189
  %t200 = and i1 %t198, %t199
  br i1 %t200, label %L234, label %L235, !prof !0
L234:
  br label %L204  ; slice bound outside array
L235:
  %t201 = sub i32 %t186, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t185, i32 %t201  ; &A (slice'FIRST)
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.slot.203, i32 0
  store i32 %t186, ptr %a1.first.addr.204
  %a1.last.addr.205 = getelementptr inbounds i32, ptr %a.bounds.slot.203, i32 1
  store i32 %t189, ptr %a1.last.addr.205
  %fat.data.206 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.207 = insertvalue {ptr, ptr} %fat.data.206, ptr %a.bounds.slot.203, 1
  %a.bounds.208 = extractvalue {ptr, ptr} %fat.207, 1
  %a1.first.addr.209 = getelementptr inbounds i32, ptr %a.bounds.208, i32 0
  %a1.first.210 = load i32, ptr %a1.first.addr.209
  %a1.last.addr.211 = getelementptr inbounds i32, ptr %a.bounds.208, i32 1
  %a1.last.212 = load i32, ptr %a1.last.addr.211
  %t215 = icmp sle i32 %a1.first.210, %a1.last.212
  %t216 = icmp slt i32 %a1.first.210, 1
  %t217 = icmp sgt i32 %a1.first.210, 2147483647
  %t218 = or i1 %t216, %t217  ; low bound outside index subtype
  %t219 = icmp slt i32 %a1.last.212, 1
  %t220 = icmp sgt i32 %a1.last.212, 2147483647
  %t221 = or i1 %t219, %t220  ; high bound outside index subtype
  %t222 = or i1 %t218, %t221
  %t223 = and i1 %t215, %t222  ; non-null dim bound outside index subtype
  br i1 %t223, label %L236, label %L237, !prof !0
L236:
  br label %L204  ; array bound outside target index subtype
L237:
  %t224 = add i32 %__level, 0  ; the master in hand
  %t225 = add i32 %t224, 1  ; the callee's activation level
  %t226 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12826, {ptr, ptr} %fat.183, {ptr, ptr} %fat.207, i32 %t225, i32 %t226)
  ; [sparrow-open_telemetry.adb:170:7]
  ; CALL Member
  ; apply Member (procedure)
  %t228 = getelementptr [4 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %t228, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr @.bnd12, 1
  ; apply Long (type conversion)
  ; [sparrow-open_telemetry.adb:170:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t232 = getelementptr i8, ptr %item_s12827, i64 133  ; field
  %t233 = load i8, ptr %t232  ; .Kind
  %t235 = icmp eq i8 %t233, 0
  %t236 = zext i1 %t235 to i8
  %t237 = icmp ne i8 %t236, 0
  br i1 %t237, label %L239, label %L240  ; IF expression condition
L239:
  %t238 = add i32 0, 2
  br label %L241
L241:
  br label %L238
L240:
  %t239 = add i32 0, 1
  br label %L242
L242:
  br label %L238
L238:
  %t240 = phi i32 [ %t238, %L241 ], [ %t239, %L242 ]
  %t241 = sext i32 %t240 to i64
  %t242 = add i32 %__level, 0  ; the master in hand
  %t243 = add i32 %t242, 1  ; the callee's activation level
  %t244 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12826, {ptr, ptr} %fat.230, i64 %t241, i32 %t243, i32 %t244)
  ; [sparrow-open_telemetry.adb:171:7]
  ; CALL Member
  ; apply Member (procedure)
  %t246 = getelementptr [17 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.247 = insertvalue {ptr, ptr} undef, ptr %t246, 0
  %fat.248 = insertvalue {ptr, ptr} %fat.data.247, ptr @.bnd13, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Image (function)
  ; apply Long (type conversion)
  %t250 = getelementptr i8, ptr %item_s12827, i64 338  ; field
  %t251 = load i64, ptr %t250  ; .Started
  ; bound check omitted: the operands confine the value to Long
  %t252 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918(i64 %t251)
  %a.bounds.253 = extractvalue {ptr, ptr} %t252, 1
  %a1.first.addr.254 = getelementptr inbounds i32, ptr %a.bounds.253, i32 0
  %a1.first.255 = load i32, ptr %a1.first.addr.254
  %a1.last.addr.256 = getelementptr inbounds i32, ptr %a.bounds.253, i32 1
  %a1.last.257 = load i32, ptr %a1.last.addr.256
  %t260 = icmp sle i32 %a1.first.255, %a1.last.257
  %t261 = icmp slt i32 %a1.first.255, 1
  %t262 = icmp sgt i32 %a1.first.255, 2147483647
  %t263 = or i1 %t261, %t262  ; low bound outside index subtype
  %t264 = icmp slt i32 %a1.last.257, 1
  %t265 = icmp sgt i32 %a1.last.257, 2147483647
  %t266 = or i1 %t264, %t265  ; high bound outside index subtype
  %t267 = or i1 %t263, %t266
  %t268 = and i1 %t260, %t267  ; non-null dim bound outside index subtype
  br i1 %t268, label %L243, label %L244, !prof !0
L243:
  br label %L204  ; array bound outside target index subtype
L244:
  %t269 = add i32 %__level, 0  ; the master in hand
  %t270 = add i32 %t269, 1  ; the callee's activation level
  %t271 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12826, {ptr, ptr} %fat.248, {ptr, ptr} %t252, i32 %t270, i32 %t271)
  ; [sparrow-open_telemetry.adb:172:7]
  ; CALL Member
  ; apply Member (procedure)
  %t273 = getelementptr [15 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.274 = insertvalue {ptr, ptr} undef, ptr %t273, 0
  %fat.275 = insertvalue {ptr, ptr} %fat.data.274, ptr @.bnd14, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Image (function)
  ; apply Long (type conversion)
  %t277 = getelementptr i8, ptr %item_s12827, i64 346  ; field
  %t278 = load i64, ptr %t277  ; .Ended
  ; bound check omitted: the operands confine the value to Long
  %t279 = call {ptr, ptr} @sparrow__open_telemetry__image_s3903280918(i64 %t278)
  %a.bounds.280 = extractvalue {ptr, ptr} %t279, 1
  %a1.first.addr.281 = getelementptr inbounds i32, ptr %a.bounds.280, i32 0
  %a1.first.282 = load i32, ptr %a1.first.addr.281
  %a1.last.addr.283 = getelementptr inbounds i32, ptr %a.bounds.280, i32 1
  %a1.last.284 = load i32, ptr %a1.last.addr.283
  %t287 = icmp sle i32 %a1.first.282, %a1.last.284
  %t288 = icmp slt i32 %a1.first.282, 1
  %t289 = icmp sgt i32 %a1.first.282, 2147483647
  %t290 = or i1 %t288, %t289  ; low bound outside index subtype
  %t291 = icmp slt i32 %a1.last.284, 1
  %t292 = icmp sgt i32 %a1.last.284, 2147483647
  %t293 = or i1 %t291, %t292  ; high bound outside index subtype
  %t294 = or i1 %t290, %t293
  %t295 = and i1 %t287, %t294  ; non-null dim bound outside index subtype
  br i1 %t295, label %L245, label %L246, !prof !0
L245:
  br label %L204  ; array bound outside target index subtype
L246:
  %t296 = add i32 %__level, 0  ; the master in hand
  %t297 = add i32 %t296, 1  ; the callee's activation level
  %t298 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12826, {ptr, ptr} %fat.275, {ptr, ptr} %t279, i32 %t297, i32 %t298)
  ; [sparrow-open_telemetry.adb:173:7]
  ; CALL Key
  ; apply Key (procedure)
  %t300 = getelementptr [10 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.301 = insertvalue {ptr, ptr} undef, ptr %t300, 0
  %fat.302 = insertvalue {ptr, ptr} %fat.data.301, ptr @.bnd15, 1
  %t303 = add i32 %__level, 0  ; the master in hand
  %t304 = add i32 %t303, 1  ; the callee's activation level
  %t305 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12826, {ptr, ptr} %fat.302, i32 %t304, i32 %t305)
  ; [sparrow-open_telemetry.adb:174:7]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t307 = add i32 %__level, 0  ; the master in hand
  %t308 = add i32 %t307, 1  ; the callee's activation level
  %t309 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12826, i32 %t308, i32 %t309)
  ; [sparrow-open_telemetry.adb:175:7]
  ; IF statement
  ; -- evaluate condition
  %t311 = getelementptr i8, ptr %item_s12827, i64 133  ; field
  %t312 = load i8, ptr %t311  ; .Kind
  %t314 = icmp eq i8 %t312, 0
  %t315 = zext i1 %t314 to i8
  %t316 = icmp ne i8 %t315, 0
  br i1 %t316, label %L248, label %L249  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L248:
  ; [sparrow-open_telemetry.adb:176:10]
  ; CALL Attribute
  ; apply Attribute (procedure)
  %t318 = getelementptr [19 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.319 = insertvalue {ptr, ptr} undef, ptr %t318, 0
  %fat.320 = insertvalue {ptr, ptr} %fat.data.319, ptr @.bnd16, 1
  ; apply To_Str (function)
  %t323 = getelementptr i8, ptr %item_s12827, i64 355  ; field
  %t324 = load i8, ptr %t323  ; .Verb
  %t325 = sext i8 %t324 to i32
  %t326 = call {ptr, ptr} @__ada_enum_image(ptr @.enum_lit1, i32 8, i32 %t325)  ; 'IMAGE
  %t327 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t326)
  %t328 = add i32 %__level, 0  ; the master in hand
  %t329 = add i32 %t328, 1  ; the callee's activation level
  %t330 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__open_telemetry__attribute_s3614597685(ptr %json_s12826, {ptr, ptr} %fat.320, {ptr, ptr} %t327, i32 %t329, i32 %t330)
  ; [sparrow-open_telemetry.adb:177:10]
  ; IF statement
  ; -- evaluate condition
  %t332 = getelementptr i8, ptr %item_s12827, i64 556  ; field
  %t333 = load i32, ptr %t332  ; .Route_Length
  %t334 = add i32 0, 0
  %t335 = icmp sgt i32 %t333, %t334
  %t336 = zext i1 %t335 to i8
  %t337 = icmp ne i8 %t336, 0
  br i1 %t337, label %L251, label %L252  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L251:
  ; [sparrow-open_telemetry.adb:178:13]
  ; CALL Attribute
  ; apply Attribute (procedure)
  %t339 = getelementptr [10 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.340 = insertvalue {ptr, ptr} undef, ptr %t339, 0
  %fat.341 = insertvalue {ptr, ptr} %fat.data.340, ptr @.bnd17, 1
  %t343 = getelementptr i8, ptr %item_s12827, i64 356  ; field
  %t344 = add i32 0, 1
  %t346 = getelementptr i8, ptr %item_s12827, i64 556  ; field
  %t347 = load i32, ptr %t346  ; .Route_Length
  %t350 = icmp slt i32 %t344, 1
  %t351 = icmp sgt i32 %t344, 200
  %t352 = or i1 %t350, %t351
  %t353 = icmp slt i32 %t347, 1
  %t354 = or i1 %t352, %t353
  %t355 = icmp sgt i32 %t347, 200
  %t356 = or i1 %t354, %t355
  %t357 = icmp sle i32 %t344, %t347
  %t358 = and i1 %t356, %t357
  br i1 %t358, label %L253, label %L254, !prof !0
L253:
  br label %L204  ; slice bound outside array
L254:
  %t359 = sub i32 %t344, 1
  %slice.data.360 = getelementptr inbounds [1 x i8], ptr %t343, i32 %t359  ; &A (slice'FIRST)
  %a1.first.addr.362 = getelementptr inbounds i32, ptr %a.bounds.slot.361, i32 0
  store i32 %t344, ptr %a1.first.addr.362
  %a1.last.addr.363 = getelementptr inbounds i32, ptr %a.bounds.slot.361, i32 1
  store i32 %t347, ptr %a1.last.addr.363
  %fat.data.364 = insertvalue {ptr, ptr} undef, ptr %slice.data.360, 0
  %fat.365 = insertvalue {ptr, ptr} %fat.data.364, ptr %a.bounds.slot.361, 1
  %t366 = add i32 %__level, 0  ; the master in hand
  %t367 = add i32 %t366, 1  ; the callee's activation level
  %t368 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__open_telemetry__attribute_s3614597685(ptr %json_s12826, {ptr, ptr} %fat.341, {ptr, ptr} %fat.365, i32 %t367, i32 %t368)
  br label %L250
L252:
  br label %L250
  ; -- END IF
L250:
  ; [sparrow-open_telemetry.adb:180:10]
  ; CALL Attribute
  ; apply Attribute (procedure)
  %t370 = getelementptr [8 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.371 = insertvalue {ptr, ptr} undef, ptr %t370, 0
  %fat.372 = insertvalue {ptr, ptr} %fat.data.371, ptr @.bnd18, 1
  %t374 = getelementptr i8, ptr %item_s12827, i64 560  ; field
  %t375 = add i32 0, 1
  %t377 = getelementptr i8, ptr %item_s12827, i64 760  ; field
  %t378 = load i32, ptr %t377  ; .Path_Length
  %t381 = icmp slt i32 %t375, 1
  %t382 = icmp sgt i32 %t375, 200
  %t383 = or i1 %t381, %t382
  %t384 = icmp slt i32 %t378, 1
  %t385 = or i1 %t383, %t384
  %t386 = icmp sgt i32 %t378, 200
  %t387 = or i1 %t385, %t386
  %t388 = icmp sle i32 %t375, %t378
  %t389 = and i1 %t387, %t388
  br i1 %t389, label %L255, label %L256, !prof !0
L255:
  br label %L204  ; slice bound outside array
L256:
  %t390 = sub i32 %t375, 1
  %slice.data.391 = getelementptr inbounds [1 x i8], ptr %t374, i32 %t390  ; &A (slice'FIRST)
  %a1.first.addr.393 = getelementptr inbounds i32, ptr %a.bounds.slot.392, i32 0
  store i32 %t375, ptr %a1.first.addr.393
  %a1.last.addr.394 = getelementptr inbounds i32, ptr %a.bounds.slot.392, i32 1
  store i32 %t378, ptr %a1.last.addr.394
  %fat.data.395 = insertvalue {ptr, ptr} undef, ptr %slice.data.391, 0
  %fat.396 = insertvalue {ptr, ptr} %fat.data.395, ptr %a.bounds.slot.392, 1
  %t397 = add i32 %__level, 0  ; the master in hand
  %t398 = add i32 %t397, 1  ; the callee's activation level
  %t399 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__open_telemetry__attribute_s3614597685(ptr %json_s12826, {ptr, ptr} %fat.372, {ptr, ptr} %fat.396, i32 %t398, i32 %t399)
  ; [sparrow-open_telemetry.adb:181:10]
  ; CALL Attribute
  ; apply Attribute (procedure)
  %t401 = getelementptr [25 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.402 = insertvalue {ptr, ptr} undef, ptr %t401, 0
  %fat.403 = insertvalue {ptr, ptr} %fat.data.402, ptr @.bnd19, 1
  ; apply Long (type conversion)
  %t405 = getelementptr i8, ptr %item_s12827, i64 764  ; field
  %t406 = load i32, ptr %t405  ; .Status
  %t407 = sext i32 %t406 to i64
  %t408 = add i32 %__level, 0  ; the master in hand
  %t409 = add i32 %t408, 1  ; the callee's activation level
  %t410 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__open_telemetry__attribute_s3561130044(ptr %json_s12826, {ptr, ptr} %fat.403, i64 %t407, i32 %t409, i32 %t410)
  br label %L247
L249:
  br label %L247
  ; -- END IF
L247:
  ; [sparrow-open_telemetry.adb:183:7]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t412 = add i32 %__level, 0  ; the master in hand
  %t413 = add i32 %t412, 1  ; the callee's activation level
  %t414 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12826, i32 %t413, i32 %t414)
  ; [sparrow-open_telemetry.adb:184:7]
  ; IF statement
  ; -- evaluate condition
  %t416 = getelementptr i8, ptr %item_s12827, i64 354  ; field
  %t417 = load i8, ptr %t416  ; .Failed
  %t418 = icmp ne i8 %t417, 0
  br i1 %t418, label %L258, label %L259  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L258:
  ; [sparrow-open_telemetry.adb:185:10]
  ; CALL Key
  ; apply Key (procedure)
  %t420 = getelementptr [6 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.421 = insertvalue {ptr, ptr} undef, ptr %t420, 0
  %fat.422 = insertvalue {ptr, ptr} %fat.data.421, ptr @.bnd20, 1
  %t423 = add i32 %__level, 0  ; the master in hand
  %t424 = add i32 %t423, 1  ; the callee's activation level
  %t425 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12826, {ptr, ptr} %fat.422, i32 %t424, i32 %t425)
  ; [sparrow-open_telemetry.adb:186:10]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t427 = add i32 %__level, 0  ; the master in hand
  %t428 = add i32 %t427, 1  ; the callee's activation level
  %t429 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12826, i32 %t428, i32 %t429)
  ; [sparrow-open_telemetry.adb:187:10]
  ; CALL Member
  ; apply Member (procedure)
  %t431 = getelementptr [4 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.432 = insertvalue {ptr, ptr} undef, ptr %t431, 0
  %fat.433 = insertvalue {ptr, ptr} %fat.data.432, ptr @.bnd21, 1
  %t434 = add i32 0, 2
  %t435 = sext i32 %t434 to i64
  %t436 = add i32 %__level, 0  ; the master in hand
  %t437 = add i32 %t436, 1  ; the callee's activation level
  %t438 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12826, {ptr, ptr} %fat.433, i64 %t435, i32 %t437, i32 %t438)
  ; [sparrow-open_telemetry.adb:188:10]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t440 = add i32 %__level, 0  ; the master in hand
  %t441 = add i32 %t440, 1  ; the callee's activation level
  %t442 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12826, i32 %t441, i32 %t442)
  br label %L257
L259:
  br label %L257
  ; -- END IF
L257:
  ; [sparrow-open_telemetry.adb:190:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t444 = add i32 %__level, 0  ; the master in hand
  %t445 = add i32 %t444, 1  ; the callee's activation level
  %t446 = load i32, ptr %json_s12826.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12826, i32 %t445, i32 %t446)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Write_Request
  ; [sparrow-open_telemetry.adb:196:4]
; ============================================================
define void @sparrow__open_telemetry__write_request_s2249452800(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %items_s12836 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t8 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t11 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t12 = load i64, ptr @__rt_cbnd_1
  store i64 %t12, ptr %t11
  %json_s12837 = alloca [203 x i8], align 8  ; record type
  %t22 = alloca ptr
  %t41 = alloca i64  ; element index
  %item__component_s12838 = alloca ptr  ; the component this iteration names
  %t185 = alloca i64  ; which component the iteration is at
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L261, label %L260, !prof !1  ; stack extent probe
L260:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L261
L261:
  %into_s12835 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %items_s12836
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-open_telemetry.adb:197:7]
  ; VAR Json : ptr
  ; apply To_Buffer (function)
  %t7 = ptrtoint ptr %into_s12835 to i64  ; 'ADDRESS
  store i64 %t7, ptr %t8  ; UC src
  %t9 = load ptr, ptr %t8  ; UC dst
  %t10 = ptrtoint ptr %t9 to i64
  store i64 %t10, ptr @__rt_cbnd_1
  store i64 %t10, ptr %t11
  %t13 = getelementptr i8, ptr %json_s12837, i64 0
  call void @llvm.memset.p0.i64(ptr %t13, i8 0, i64 203, i1 false)  ; cleared
  %t14 = getelementptr i8, ptr %json_s12837, i64 0
  %t15 = load i64, ptr %t11
  %t16 = inttoptr i64 %t15 to ptr
  %t17 = icmp eq ptr %t16, null
  br i1 %t17, label %L262, label %L263, !prof !0
L262:
  br label %L264
L264:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; access check (null exclusion)
  unreachable
L263:
  %t19 = getelementptr i8, ptr %t14, i64 0  ; field
  store ptr %t16, ptr %t19  ; .Into
  %t20 = getelementptr i8, ptr %t14, i64 0  ; field
  %t21 = load ptr, ptr %t20  ; .Into
  store ptr %t21, ptr %t22
  %t23 = getelementptr i8, ptr %t14, i64 0  ; Into disc bind
  %t24 = getelementptr i8, ptr %t14, i64 8  ; State
  %t25 = add i32 0, 0
  %t28 = icmp sge i32 %t25, 0
  %t29 = icmp sle i32 %t25, 64
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L266, label %L265, !prof !1
L265:
  br label %L264  ; bound check
L266:
  %t31 = getelementptr i8, ptr %t24, i64 192  ; Current default
  %t32 = trunc i32 %t25 to i8
  store i8 %t32, ptr %t31
  %t34 = getelementptr i8, ptr %t24, i64 193  ; Done default
  store i8 0, ptr %t34
  %t36 = getelementptr i8, ptr %t24, i64 194  ; Sound default
  store i8 1, ptr %t36
  %t39 = getelementptr i8, ptr %t24, i64 0  ; Levels
  %t43 = icmp uge i64 0, 64
  br i1 %t43, label %L270, label %L267, !prof !5  ; -> loop.exit / loop.init
L267:
  store i64 0, ptr %t41
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L268
L268:
  %t45 = load i64, ptr %t41
  %t46 = mul i64 %t45, 3
  %t47 = getelementptr i8, ptr %t39, i64 %t46
  %t49 = getelementptr i8, ptr %t47, i64 0  ; In_Object default
  store i8 0, ptr %t49
  %t51 = getelementptr i8, ptr %t47, i64 1  ; Has_Items default
  store i8 0, ptr %t51
  %t53 = getelementptr i8, ptr %t47, i64 2  ; After_Key default
  store i8 0, ptr %t53
  br label %L269
L269:
  %t54 = add nuw i64 %t45, 1
  store i64 %t54, ptr %t41
  %t55 = icmp ult i64 %t54, 64
  br i1 %t55, label %L268, label %L270
L270:
  ; [sparrow-open_telemetry.adb:199:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t57 = add i32 1, 0  ; static level of the master in hand
  %t58 = add i32 %t57, 1  ; the callee's activation level
  %t59 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12837, i32 %t58, i32 %t59)
  ; [sparrow-open_telemetry.adb:200:7]
  ; CALL Key
  ; apply Key (procedure)
  %t61 = getelementptr [13 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  %t64 = add i32 1, 0  ; static level of the master in hand
  %t65 = add i32 %t64, 1  ; the callee's activation level
  %t66 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12837, {ptr, ptr} %fat, i32 %t65, i32 %t66)
  ; [sparrow-open_telemetry.adb:201:7]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t68 = add i32 1, 0  ; static level of the master in hand
  %t69 = add i32 %t68, 1  ; the callee's activation level
  %t70 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12837, i32 %t69, i32 %t70)
  ; [sparrow-open_telemetry.adb:202:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t72 = add i32 1, 0  ; static level of the master in hand
  %t73 = add i32 %t72, 1  ; the callee's activation level
  %t74 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12837, i32 %t73, i32 %t74)
  ; [sparrow-open_telemetry.adb:203:7]
  ; CALL Key
  ; apply Key (procedure)
  %t76 = getelementptr [8 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr @.bnd23, 1
  %t79 = add i32 1, 0  ; static level of the master in hand
  %t80 = add i32 %t79, 1  ; the callee's activation level
  %t81 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12837, {ptr, ptr} %fat.78, i32 %t80, i32 %t81)
  ; [sparrow-open_telemetry.adb:204:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t83 = add i32 1, 0  ; static level of the master in hand
  %t84 = add i32 %t83, 1  ; the callee's activation level
  %t85 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12837, i32 %t84, i32 %t85)
  ; [sparrow-open_telemetry.adb:205:7]
  ; CALL Key
  ; apply Key (procedure)
  %t87 = getelementptr [10 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr @.bnd24, 1
  %t90 = add i32 1, 0  ; static level of the master in hand
  %t91 = add i32 %t90, 1  ; the callee's activation level
  %t92 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12837, {ptr, ptr} %fat.89, i32 %t91, i32 %t92)
  ; [sparrow-open_telemetry.adb:206:7]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t94 = add i32 1, 0  ; static level of the master in hand
  %t95 = add i32 %t94, 1  ; the callee's activation level
  %t96 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12837, i32 %t95, i32 %t96)
  ; [sparrow-open_telemetry.adb:207:7]
  ; CALL Attribute
  ; apply Attribute (procedure)
  %t98 = getelementptr [12 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.99 = insertvalue {ptr, ptr} undef, ptr %t98, 0
  %fat.100 = insertvalue {ptr, ptr} %fat.data.99, ptr @.bnd25, 1
  ; apply To_Str (function)
  %t102 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @sparrow__open_telemetry__service_name)
  %t103 = add i32 1, 0  ; static level of the master in hand
  %t104 = add i32 %t103, 1  ; the callee's activation level
  %t105 = add i32 1, 0  ; static level
  call void @sparrow__open_telemetry__attribute_s3614597685(ptr %json_s12837, {ptr, ptr} %fat.100, {ptr, ptr} %t102, i32 %t104, i32 %t105)
  ; [sparrow-open_telemetry.adb:208:7]
  ; CALL Attribute
  ; apply Attribute (procedure)
  %t107 = getelementptr [18 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %t107, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr @.bnd26, 1
  %t110 = getelementptr [7 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.111 = insertvalue {ptr, ptr} undef, ptr %t110, 0
  %fat.112 = insertvalue {ptr, ptr} %fat.data.111, ptr @.bnd27, 1
  %t113 = add i32 1, 0  ; static level of the master in hand
  %t114 = add i32 %t113, 1  ; the callee's activation level
  %t115 = add i32 1, 0  ; static level
  call void @sparrow__open_telemetry__attribute_s3614597685(ptr %json_s12837, {ptr, ptr} %fat.109, {ptr, ptr} %fat.112, i32 %t114, i32 %t115)
  ; [sparrow-open_telemetry.adb:209:7]
  ; CALL Attribute
  ; apply Attribute (procedure)
  %t117 = getelementptr [22 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd28, 1
  %t120 = getelementptr [3 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr @.bnd29, 1
  %t123 = add i32 1, 0  ; static level of the master in hand
  %t124 = add i32 %t123, 1  ; the callee's activation level
  %t125 = add i32 1, 0  ; static level
  call void @sparrow__open_telemetry__attribute_s3614597685(ptr %json_s12837, {ptr, ptr} %fat.119, {ptr, ptr} %fat.122, i32 %t124, i32 %t125)
  ; [sparrow-open_telemetry.adb:210:7]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t127 = add i32 1, 0  ; static level of the master in hand
  %t128 = add i32 %t127, 1  ; the callee's activation level
  %t129 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12837, i32 %t128, i32 %t129)
  ; [sparrow-open_telemetry.adb:211:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t131 = add i32 1, 0  ; static level of the master in hand
  %t132 = add i32 %t131, 1  ; the callee's activation level
  %t133 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12837, i32 %t132, i32 %t133)
  ; [sparrow-open_telemetry.adb:212:7]
  ; CALL Key
  ; apply Key (procedure)
  %t135 = getelementptr [10 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.136 = insertvalue {ptr, ptr} undef, ptr %t135, 0
  %fat.137 = insertvalue {ptr, ptr} %fat.data.136, ptr @.bnd30, 1
  %t138 = add i32 1, 0  ; static level of the master in hand
  %t139 = add i32 %t138, 1  ; the callee's activation level
  %t140 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12837, {ptr, ptr} %fat.137, i32 %t139, i32 %t140)
  ; [sparrow-open_telemetry.adb:213:7]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t142 = add i32 1, 0  ; static level of the master in hand
  %t143 = add i32 %t142, 1  ; the callee's activation level
  %t144 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12837, i32 %t143, i32 %t144)
  ; [sparrow-open_telemetry.adb:214:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t146 = add i32 1, 0  ; static level of the master in hand
  %t147 = add i32 %t146, 1  ; the callee's activation level
  %t148 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12837, i32 %t147, i32 %t148)
  ; [sparrow-open_telemetry.adb:215:7]
  ; CALL Key
  ; apply Key (procedure)
  %t150 = getelementptr [5 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %t150, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr @.bnd31, 1
  %t153 = add i32 1, 0  ; static level of the master in hand
  %t154 = add i32 %t153, 1  ; the callee's activation level
  %t155 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12837, {ptr, ptr} %fat.152, i32 %t154, i32 %t155)
  ; [sparrow-open_telemetry.adb:216:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t157 = add i32 1, 0  ; static level of the master in hand
  %t158 = add i32 %t157, 1  ; the callee's activation level
  %t159 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12837, i32 %t158, i32 %t159)
  ; [sparrow-open_telemetry.adb:217:7]
  ; CALL Member
  ; apply Member (procedure)
  %t161 = getelementptr [4 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.162 = insertvalue {ptr, ptr} undef, ptr %t161, 0
  %fat.163 = insertvalue {ptr, ptr} %fat.data.162, ptr @.bnd32, 1
  %t164 = getelementptr [7 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.165 = insertvalue {ptr, ptr} undef, ptr %t164, 0
  %fat.166 = insertvalue {ptr, ptr} %fat.data.165, ptr @.bnd33, 1
  %t167 = add i32 1, 0  ; static level of the master in hand
  %t168 = add i32 %t167, 1  ; the callee's activation level
  %t169 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12837, {ptr, ptr} %fat.163, {ptr, ptr} %fat.166, i32 %t168, i32 %t169)
  ; [sparrow-open_telemetry.adb:218:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t171 = add i32 1, 0  ; static level of the master in hand
  %t172 = add i32 %t171, 1  ; the callee's activation level
  %t173 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12837, i32 %t172, i32 %t173)
  ; [sparrow-open_telemetry.adb:219:7]
  ; CALL Key
  ; apply Key (procedure)
  %t175 = getelementptr [5 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr @.bnd34, 1
  %t178 = add i32 1, 0  ; static level of the master in hand
  %t179 = add i32 %t178, 1  ; the callee's activation level
  %t180 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12837, {ptr, ptr} %fat.177, i32 %t179, i32 %t180)
  ; [sparrow-open_telemetry.adb:220:7]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t182 = add i32 1, 0  ; static level of the master in hand
  %t183 = add i32 %t182, 1  ; the callee's activation level
  %t184 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12837, i32 %t183, i32 %t184)
  ; [sparrow-open_telemetry.adb:221:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t186 = load {ptr, ptr}, ptr %items_s12836
  %a.data = extractvalue {ptr, ptr} %t186, 0
  %a.bounds = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t193 = sext i32 %a1.first to i64
  %t194 = sext i32 %a1.last to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %Item.last = sub i64 %t198, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t198, 0
  br i1 %Item.none, label %L274, label %L271, !prof !5  ; -> loop.exit / loop.init
L271:
  store i64 0, ptr %t185
  %iteration.mark.202 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L272
L272:
  %t203 = load i64, ptr %t185
  %a.elt.addr = getelementptr inbounds [768 x i8], ptr %a.data, i64 %t203  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__component_s12838  ; the component this iteration names
  ; [sparrow-open_telemetry.adb:222:10]
  ; CALL Write_Span
  ; apply Write_Span (procedure)
  %t206 = load ptr, ptr %item__component_s12838  ; renamed address
  %t207 = add i32 1, 0  ; static level of the master in hand
  %t208 = add i32 %t207, 1  ; the callee's activation level
  %t209 = add i32 1, 0  ; static level
  call void @sparrow__open_telemetry__write_span_s3682499208(ptr %json_s12837, ptr %t206, i32 %t208, i32 %t209)
  br label %L273
L273:
  %t210 = icmp eq i64 %t203, %Item.last
  br i1 %t210, label %L274, label %L275  ; -> loop.exit / loop.inc
L275:
  %t211 = add nsw i64 %t203, 1
  store i64 %t211, ptr %t185
  br label %L272
L274:
  ; [sparrow-open_telemetry.adb:224:7]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t213 = add i32 1, 0  ; static level of the master in hand
  %t214 = add i32 %t213, 1  ; the callee's activation level
  %t215 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12837, i32 %t214, i32 %t215)
  ; [sparrow-open_telemetry.adb:225:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t217 = add i32 1, 0  ; static level of the master in hand
  %t218 = add i32 %t217, 1  ; the callee's activation level
  %t219 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12837, i32 %t218, i32 %t219)
  ; [sparrow-open_telemetry.adb:226:7]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t221 = add i32 1, 0  ; static level of the master in hand
  %t222 = add i32 %t221, 1  ; the callee's activation level
  %t223 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12837, i32 %t222, i32 %t223)
  ; [sparrow-open_telemetry.adb:227:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t225 = add i32 1, 0  ; static level of the master in hand
  %t226 = add i32 %t225, 1  ; the callee's activation level
  %t227 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12837, i32 %t226, i32 %t227)
  ; [sparrow-open_telemetry.adb:228:7]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t229 = add i32 1, 0  ; static level of the master in hand
  %t230 = add i32 %t229, 1  ; the callee's activation level
  %t231 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12837, i32 %t230, i32 %t231)
  ; [sparrow-open_telemetry.adb:229:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t233 = add i32 1, 0  ; static level of the master in hand
  %t234 = add i32 %t233, 1  ; the callee's activation level
  %t235 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12837, i32 %t234, i32 %t235)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}

  ; [sparrow-open_telemetry.adb:235:4]
  ; VAR Failing : i8
@sparrow__open_telemetry__failing = global i8 0, align 4

; ============================================================
; PROCEDURE Send
  ; [sparrow-open_telemetry.adb:237:4]
; ============================================================
define void @sparrow__open_telemetry__send_s3595733618({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %items_s12842 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %text_s12843 = alloca [21 x i8], align 8  ; record type
  %answer_s12844 = alloca [1677 x i8], align 8  ; record type
  %t87 = alloca i64  ; element index
  %problem_s12845 = alloca [24 x i8], align 8  ; record type
  %ss.mark.204 = alloca { ptr, i64, i64 }
  %t207 = alloca ptr
  %t220 = alloca i32  ; finalization cursor
  %t222 = alloca ptr
  %t234 = alloca i32  ; finalization cursor
  %t236 = alloca ptr
  %t295 = alloca ptr  ; anonymous object
  store ptr null, ptr %t295
  %t298 = alloca ptr
  %t310 = alloca ptr
  %t324 = alloca ptr
  %occurrence_s12846 = alloca [220 x i8], align 8  ; record type
  %t342 = alloca i32  ; finalization cursor
  %t344 = alloca ptr
  %t351 = alloca ptr  ; anonymous object
  store ptr null, ptr %t351
  %t354 = alloca ptr
  %t366 = alloca ptr
  %t380 = alloca ptr
  %t497 = alloca ptr
  %t509 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L277, label %L276, !prof !1  ; stack extent probe
L276:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L277
L277:
  store {ptr, ptr} %p0, ptr %items_s12842
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L278
L280:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L279
L278:
  ; [sparrow-open_telemetry.adb:238:7]
  ; VAR Text : ptr
  %t11 = getelementptr i8, ptr %text_s12843, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 21, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %text_s12843, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L283, label %L282, !prof !1
L282:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L283:
  %t22 = getelementptr i8, ptr %t12, i64 16  ; Length default
  store i32 %t13, ptr %t22
  %t24 = getelementptr i8, ptr %t12, i64 20  ; Overflowed default
  store i8 0, ptr %t24
  %t25 = getelementptr i8, ptr %t12, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t25  ; access default = null
  ; [sparrow-open_telemetry.adb:239:7]
  ; VAR Answer : ptr
  %t26 = getelementptr i8, ptr %answer_s12844, i64 0
  call void @llvm.memset.p0.i64(ptr %t26, i8 0, i64 1677, i1 false)  ; cleared
  %t27 = getelementptr i8, ptr %answer_s12844, i64 0
  %t28 = add i32 0, 0
  %t31 = icmp sge i32 %t28, 0
  %t32 = icmp sle i32 %t28, 2147483647
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L285, label %L284, !prof !1
L284:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  %t35 = inttoptr i64 %t34 to ptr
  store ptr %t35, ptr @__current_exception  ; bound check
  %t36 = load ptr, ptr @__pending_detail
  store ptr %t36, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L285:
  %t37 = getelementptr i8, ptr %t27, i64 4  ; Status default
  store i32 %t28, ptr %t37
  %t38 = add i32 0, 0
  %t41 = icmp sge i32 %t38, 0
  %t42 = icmp sle i32 %t38, 2147483647
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L287, label %L286, !prof !1
L286:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  %t45 = inttoptr i64 %t44 to ptr
  store ptr %t45, ptr @__current_exception  ; bound check
  %t46 = load ptr, ptr @__pending_detail
  store ptr %t46, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L287:
  %t47 = getelementptr i8, ptr %t27, i64 8  ; Version default
  store i32 %t38, ptr %t47
  %t48 = getelementptr i8, ptr %t27, i64 12  ; Head
  %t49 = add i32 0, 0
  %t52 = icmp sge i32 %t49, 0
  %t53 = icmp sle i32 %t49, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L289, label %L288, !prof !1
L288:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  %t56 = inttoptr i64 %t55 to ptr
  store ptr %t56, ptr @__current_exception  ; bound check
  %t57 = load ptr, ptr @__pending_detail
  store ptr %t57, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L289:
  %t58 = getelementptr i8, ptr %t48, i64 16  ; Length default
  store i32 %t49, ptr %t58
  %t60 = getelementptr i8, ptr %t48, i64 20  ; Overflowed default
  store i8 0, ptr %t60
  %t61 = getelementptr i8, ptr %t48, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t61  ; access default = null
  %t62 = getelementptr i8, ptr %t27, i64 33  ; Parsed
  %t64 = getelementptr i8, ptr %t62, i64 0  ; Outcome
  store i8 1, ptr %t64
  %t67 = sext i8 1 to i32
  %t68 = icmp sge i32 %t67, 0
  %t69 = icmp sle i32 %t67, 2
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L291, label %L290, !prof !1
L290:
  %t71 = ptrtoint ptr @__exc.constraint_error to i64
  %t72 = inttoptr i64 %t71 to ptr
  store ptr %t72, ptr @__current_exception  ; bound check
  %t73 = load ptr, ptr @__pending_detail
  store ptr %t73, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L291:
  %t74 = getelementptr i8, ptr %t62, i64 0  ; field
  %t75 = load i8, ptr %t74  ; .Outcome
  %t76 = getelementptr i8, ptr %t62, i64 0  ; Outcome disc bind
  %t78 = icmp eq i8 %t75, 0
  br i1 %t78, label %L292, label %L293
L292:
  br label %L293
L293:
  %t80 = icmp eq i8 %t75, 0
  br i1 %t80, label %L294, label %L295
L294:
  br label %L295
L295:
  %t82 = icmp eq i8 %t75, 0
  br i1 %t82, label %L296, label %L297
L296:
  %t85 = getelementptr i8, ptr %t62, i64 9  ; Headers
  %t89 = icmp uge i64 0, 100
  br i1 %t89, label %L301, label %L298, !prof !5  ; -> loop.exit / loop.init
L298:
  store i64 0, ptr %t87
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L299
L299:
  %t91 = load i64, ptr %t87
  %t92 = mul i64 %t91, 16
  %t93 = getelementptr i8, ptr %t85, i64 %t92
  %t94 = getelementptr i8, ptr %t93, i64 0  ; Name
  %t95 = add i32 0, 1
  %t98 = icmp sge i32 %t95, 1
  %t99 = icmp sle i32 %t95, 2147483647
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L303, label %L302, !prof !1
L302:
  %t101 = ptrtoint ptr @__exc.constraint_error to i64
  %t102 = inttoptr i64 %t101 to ptr
  store ptr %t102, ptr @__current_exception  ; bound check
  %t103 = load ptr, ptr @__pending_detail
  store ptr %t103, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L303:
  %t104 = getelementptr i8, ptr %t94, i64 0  ; First default
  store i32 %t95, ptr %t104
  %t105 = add i32 0, 0
  %t108 = icmp sge i32 %t105, 0
  %t109 = icmp sle i32 %t105, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L305, label %L304, !prof !1
L304:
  %t111 = ptrtoint ptr @__exc.constraint_error to i64
  %t112 = inttoptr i64 %t111 to ptr
  store ptr %t112, ptr @__current_exception  ; bound check
  %t113 = load ptr, ptr @__pending_detail
  store ptr %t113, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L305:
  %t114 = getelementptr i8, ptr %t94, i64 4  ; Last default
  store i32 %t105, ptr %t114
  %t115 = getelementptr i8, ptr %t93, i64 8  ; Value
  %t116 = add i32 0, 1
  %t119 = icmp sge i32 %t116, 1
  %t120 = icmp sle i32 %t116, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L307, label %L306, !prof !1
L306:
  %t122 = ptrtoint ptr @__exc.constraint_error to i64
  %t123 = inttoptr i64 %t122 to ptr
  store ptr %t123, ptr @__current_exception  ; bound check
  %t124 = load ptr, ptr @__pending_detail
  store ptr %t124, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L307:
  %t125 = getelementptr i8, ptr %t115, i64 0  ; First default
  store i32 %t116, ptr %t125
  %t126 = add i32 0, 0
  %t129 = icmp sge i32 %t126, 0
  %t130 = icmp sle i32 %t126, 2147483647
  %t131 = and i1 %t129, %t130
  br i1 %t131, label %L309, label %L308, !prof !1
L308:
  %t132 = ptrtoint ptr @__exc.constraint_error to i64
  %t133 = inttoptr i64 %t132 to ptr
  store ptr %t133, ptr @__current_exception  ; bound check
  %t134 = load ptr, ptr @__pending_detail
  store ptr %t134, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L309:
  %t135 = getelementptr i8, ptr %t115, i64 4  ; Last default
  store i32 %t126, ptr %t135
  br label %L300
L300:
  %t136 = add nuw i64 %t91, 1
  store i64 %t136, ptr %t87
  %t137 = icmp ult i64 %t136, 100
  br i1 %t137, label %L299, label %L301
L301:
  br label %L297
L297:
  %t139 = icmp eq i8 %t75, 0
  br i1 %t139, label %L310, label %L311
L310:
  br label %L311
L311:
  %t141 = icmp eq i8 %t75, 0
  br i1 %t141, label %L312, label %L313
L312:
  br label %L313
L313:
  %t143 = icmp eq i8 %t75, 0
  br i1 %t143, label %L314, label %L315
L314:
  br label %L315
L315:
  %t145 = icmp eq i8 %t75, 0
  br i1 %t145, label %L316, label %L317
L316:
  br label %L317
L317:
  %t147 = icmp eq i8 %t75, 0
  br i1 %t147, label %L318, label %L319
L318:
  %t150 = icmp sgt i8 1, 100
  br i1 %t150, label %L320, label %L321
L321:
  %t153 = sext i8 1 to i32
  %t154 = icmp sge i32 %t153, 1
  %t155 = icmp sle i32 %t153, 100
  %t156 = and i1 %t154, %t155
  br i1 %t156, label %L323, label %L322, !prof !1
L322:
  %t157 = ptrtoint ptr @__exc.constraint_error to i64
  %t158 = inttoptr i64 %t157 to ptr
  store ptr %t158, ptr @__current_exception  ; bound check
  %t159 = load ptr, ptr @__pending_detail
  store ptr %t159, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L323:
  %t162 = sext i8 100 to i32
  %t163 = icmp sge i32 %t162, 1
  %t164 = icmp sle i32 %t162, 100
  %t165 = and i1 %t163, %t164
  br i1 %t165, label %L325, label %L324, !prof !1
L324:
  %t166 = ptrtoint ptr @__exc.constraint_error to i64
  %t167 = inttoptr i64 %t166 to ptr
  store ptr %t167, ptr @__current_exception  ; bound check
  %t168 = load ptr, ptr @__pending_detail
  store ptr %t168, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L325:
  br label %L320
L320:
  br label %L319
L319:
  %t169 = getelementptr i8, ptr %t27, i64 1656  ; Content
  %t170 = add i32 0, 0
  %t173 = icmp sge i32 %t170, 0
  %t174 = icmp sle i32 %t170, 2147483647
  %t175 = and i1 %t173, %t174
  br i1 %t175, label %L327, label %L326, !prof !1
L326:
  %t176 = ptrtoint ptr @__exc.constraint_error to i64
  %t177 = inttoptr i64 %t176 to ptr
  store ptr %t177, ptr @__current_exception  ; bound check
  %t178 = load ptr, ptr @__pending_detail
  store ptr %t178, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L327:
  %t179 = getelementptr i8, ptr %t169, i64 16  ; Length default
  store i32 %t170, ptr %t179
  %t181 = getelementptr i8, ptr %t169, i64 20  ; Overflowed default
  store i8 0, ptr %t181
  %t182 = getelementptr i8, ptr %t169, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t182  ; access default = null
  invoke void @sparrow__client__response.initialize(ptr %answer_s12844)
          to label %L328 unwind label %L281
L328:
  store i32 1, ptr %t7
  ; [sparrow-open_telemetry.adb:240:7]
  ; VAR Problem : ptr
  %t184 = getelementptr i8, ptr %problem_s12845, i64 0
  call void @llvm.memset.p0.i64(ptr %t184, i8 0, i64 24, i1 false)  ; cleared
  %t185 = getelementptr i8, ptr %problem_s12845, i64 0
  %t186 = inttoptr i64 0 to ptr
  %t187 = getelementptr i8, ptr %t185, i64 4  ; Data default
  %t189 = icmp eq ptr %t186, null
  br i1 %t189, label %L330, label %L329
L329:
  %t190 = load {ptr, ptr}, ptr %t186
  br label %L331
L330:
  br label %L331
L331:
  %t188 = phi {ptr, ptr} [ %t190, %L329 ], [ zeroinitializer, %L330 ]
  store {ptr, ptr} %t188, ptr %t187
  %t191 = add i32 0, 0
  %t194 = icmp sge i32 %t191, 0
  %t195 = icmp sle i32 %t191, 2147483647
  %t196 = and i1 %t194, %t195
  br i1 %t196, label %L333, label %L332, !prof !1
L332:
  %t197 = ptrtoint ptr @__exc.constraint_error to i64
  %t198 = inttoptr i64 %t197 to ptr
  store ptr %t198, ptr @__current_exception  ; bound check
  %t199 = load ptr, ptr @__pending_detail
  store ptr %t199, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L333:
  %t200 = getelementptr i8, ptr %t185, i64 20  ; Last default
  store i32 %t191, ptr %t200
  invoke void @sparrow__strings__str_unbound.initialize(ptr %problem_s12845)
          to label %L334 unwind label %L281
L334:
  store i32 2, ptr %t7
  ; [sparrow-open_telemetry.adb:242:7]
  ; CALL Write_Request
  ; apply Write_Request (procedure)
  %t203 = load {ptr, ptr}, ptr %items_s12842
  invoke void @sparrow__open_telemetry__write_request_s2249452800(ptr %text_s12843, {ptr, ptr} %t203)
          to label %L335 unwind label %L281
L335:
  ; [sparrow-open_telemetry.adb:243:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.205 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.205, ptr %ss.mark.204
  ; -- setup exception handler for statement part
  %t206 = call ptr @__ada_master_current()
  store ptr %t206, ptr %t207
  br label %L337
L339:
  %t208 = load ptr, ptr %t207
  call void @__ada_master_unwind(ptr %t208)
  br label %L338
L337:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-open_telemetry.adb:244:10]
  ; CALL Post
  ; apply Post (procedure)
  ; apply To_Str (function)
  %t210 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @sparrow__open_telemetry__url)
          to label %L341 unwind label %L340
L341:
  ; apply Content (function)
  %t212 = invoke {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %text_s12843)
          to label %L342 unwind label %L340
L342:
  ; apply To_Str (function)
  %t215 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @sparrow__open_telemetry__header_lines)
          to label %L343 unwind label %L340
L343:
  %t216 = getelementptr [16 x i8], ptr @.str34, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t216, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd35, 1
  invoke void @sparrow__client__post_s3974973117({ptr, ptr} %t210, {ptr, ptr} %t212, ptr %answer_s12844, {ptr, ptr} %fat, {ptr, ptr} %t215, ptr @sparrow__client__default_settings)
          to label %L344 unwind label %L340
L344:
  store i32 0, ptr %t220
  %t221 = call ptr @__ada_master_current()
  store ptr %t221, ptr %t222
  br label %L345
L347:
  %t223 = load ptr, ptr %t222
  call void @__ada_master_unwind(ptr %t223)
  br label %L346
L345:
  ; [sparrow-open_telemetry.adb:245:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Status (function)
  %t225 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s12844)
          to label %L350 unwind label %L348
L350:
  %t226 = add i32 0, 200
  %t227 = add i32 0, 299
  %t228 = icmp sge i32 %t225, %t226
  %t229 = icmp sle i32 %t225, %t227
  %t230 = and i1 %t228, %t229
  %t231 = xor i1 %t230, 1
  %t232 = zext i1 %t231 to i8
  %t233 = icmp ne i8 %t232, 0
  br i1 %t233, label %L351, label %L352  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L351:
  store i32 0, ptr %t234
  %t235 = call ptr @__ada_master_current()
  store ptr %t235, ptr %t236
  br label %L353
L355:
  %t237 = load ptr, ptr %t236
  call void @__ada_master_unwind(ptr %t237)
  br label %L354
L353:
  ; [sparrow-open_telemetry.adb:246:13]
  ; ASSIGN Problem :=
  ; apply To_Str_Unbound (function)
  %t239 = getelementptr [23 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.240 = insertvalue {ptr, ptr} undef, ptr %t239, 0
  %fat.241 = insertvalue {ptr, ptr} %fat.data.240, ptr @.bnd36, 1
  ; apply Image (function)
  ; apply Status (function)
  %t243 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s12844)
          to label %L357 unwind label %L356
L357:
  %t244 = invoke {ptr, ptr} @sparrow__strings__image_s4000210170(i32 %t243)
          to label %L358 unwind label %L356
L358:
  %a.bounds = extractvalue {ptr, ptr} %fat.241, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.241, 0
  %a.bounds.251 = extractvalue {ptr, ptr} %t244, 1
  %a1.first.addr.252 = getelementptr inbounds i32, ptr %a.bounds.251, i32 0
  %a1.first.253 = load i32, ptr %a1.first.addr.252
  %a1.last.addr.254 = getelementptr inbounds i32, ptr %a.bounds.251, i32 1
  %a1.last.255 = load i32, ptr %a1.last.addr.254
  %a.data.256 = extractvalue {ptr, ptr} %t244, 0
  %t257 = sext i32 %a1.first to i64
  %t258 = sext i32 %a1.last to i64
  %t259 = sub i64 %t258, %t257
  %t260 = add i64 %t259, 1
  %t261 = icmp sgt i64 %t257, %t258
  %t262 = select i1 %t261, i64 0, i64 %t260
  %t263 = sext i32 %a1.first.253 to i64
  %t264 = sext i32 %a1.last.255 to i64
  %t265 = sub i64 %t264, %t263
  %t266 = add i64 %t265, 1
  %t267 = icmp sgt i64 %t263, %t264
  %t268 = select i1 %t267, i64 0, i64 %t266
  %t269 = add i64 %t262, %t268
  %t270 = icmp eq i64 %t262, 0
  %t271 = select i1 %t270, i32 %a1.first.253, i32 %a1.first  ; result low (null-left → right's low)
  %t272 = sext i32 %t271 to i64
  %t273 = add i64 %t272, %t269
  %t274 = sub i64 %t273, 1  ; low + total_len - 1
  %t275 = sext i32 %a1.last.255 to i64
  %t276 = select i1 %t270, i64 %t275, i64 %t274  ; result high (null-left → right's high)
  %t277 = icmp ne i64 %t269, 0
  %t279 = sext i32 2147483647 to i64
  %t280 = icmp sgt i64 %t276, %t279
  %t281 = and i1 %t280, %t277  ; upper-bound check (non-null result)
  br i1 %t281, label %L359, label %L360, !prof !0
L359:
  %t282 = ptrtoint ptr @__exc.constraint_error to i64
  %t283 = inttoptr i64 %t282 to ptr
  store ptr %t283, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t284 = load ptr, ptr @__pending_detail
  store ptr %t284, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L355
L360:
  %a.block.bytes = add i64 %t269, 8  ; bounds and elements together
  %a.bounds.286 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L361 unwind label %L356
L361:
  %a.data.287 = getelementptr i8, ptr %a.bounds.286, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.287, ptr %a.data, i64 %t262, i1 false)
  %t288 = getelementptr i8, ptr %a.data.287, i64 %t262
  call void @llvm.memcpy.p0.p0.i64(ptr %t288, ptr %a.data.256, i64 %t268, i1 false)
  %t289 = trunc i64 %t276 to i32
  %a1.first.addr.290 = getelementptr inbounds i32, ptr %a.bounds.286, i32 0
  store i32 %t271, ptr %a1.first.addr.290
  %a1.last.addr.291 = getelementptr inbounds i32, ptr %a.bounds.286, i32 1
  store i32 %t289, ptr %a1.last.addr.291
  %fat.data.292 = insertvalue {ptr, ptr} undef, ptr %a.data.287, 0
  %fat.293 = insertvalue {ptr, ptr} %fat.data.292, ptr %a.bounds.286, 1
  %t294 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.293)
          to label %L362 unwind label %L356
L362:
  store ptr %t294, ptr %t295
  store i32 1, ptr %t234
  %t297 = call ptr @__ada_master_current()
  store ptr %t297, ptr %t298
  br label %L363
L365:
  %t299 = load ptr, ptr %t298
  call void @__ada_master_unwind(ptr %t299)
  br label %L364
L363:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %problem_s12845)
          to label %L367 unwind label %L366
L367:
  call void @llvm.memcpy.p0.p0.i64(ptr %problem_s12845, ptr %t294, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %problem_s12845)
          to label %L368 unwind label %L366
L368:
  br label %L369
L366:
  %t300 = landingpad { ptr, i32 }
          cleanup
  br label %L365
L364:
  store i8 1, ptr @__finalize_failed
  br label %L369
L369:
  %t301 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t302 = icmp ne i8 %t301, 0
  br i1 %t302, label %L370, label %L371, !prof !0
L370:
  %t303 = ptrtoint ptr @__exc.program_error to i64
  %t304 = inttoptr i64 %t303 to ptr
  store ptr %t304, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t305 = load ptr, ptr @__pending_detail
  store ptr %t305, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L355
L371:
  br label %L372
L356:
  %t306 = landingpad { ptr, i32 }
          cleanup
  br label %L355
L354:
  %t307 = call i64 @__ada_current_exception()
  %t308 = load ptr, ptr @__reported_detail
  %t309 = call ptr @__ada_master_current()
  store ptr %t309, ptr %t310
  br label %L373
L375:
  %t311 = load ptr, ptr %t310
  call void @__ada_master_unwind(ptr %t311)
  br label %L374
L373:
  br label %L377
L377:
  %t312 = load i32, ptr %t234
  switch i32 %t312, label %L378 [ i32 1, label %L379 ]
L379:
  store i32 0, ptr %t234
  %t313 = load ptr, ptr %t295
  %t314 = icmp ne ptr %t313, null
  br i1 %t314, label %L380, label %L377
L380:
  store ptr null, ptr %t295
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t313)
          to label %L381 unwind label %L376
L381:
  br label %L377
L376:
  %t315 = landingpad { ptr, i32 }
          cleanup
  br label %L375
L374:
  store i8 1, ptr @__finalize_failed
  br label %L377
L378:
  %t316 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t317 = icmp ne i8 %t316, 0
  br i1 %t317, label %L382, label %L383, !prof !0
L382:
  %t318 = ptrtoint ptr @__exc.program_error to i64
  %t319 = inttoptr i64 %t318 to ptr
  store ptr %t319, ptr @__current_exception  ; a Finalize propagated an exception
  %t320 = load ptr, ptr @__pending_detail
  store ptr %t320, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L347
L383:
  store ptr %t308, ptr @__pending_detail  ; its message goes on too
  %t321 = inttoptr i64 %t307 to ptr
  store ptr %t321, ptr @__current_exception  ; propagates after finalization
  %t322 = load ptr, ptr @__pending_detail
  store ptr %t322, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L347
L372:
  %t323 = call ptr @__ada_master_current()
  store ptr %t323, ptr %t324
  br label %L384
L386:
  %t325 = load ptr, ptr %t324
  call void @__ada_master_unwind(ptr %t325)
  br label %L385
L384:
  br label %L388
L388:
  %t326 = load i32, ptr %t234
  switch i32 %t326, label %L389 [ i32 1, label %L390 ]
L390:
  store i32 0, ptr %t234
  %t327 = load ptr, ptr %t295
  %t328 = icmp ne ptr %t327, null
  br i1 %t328, label %L391, label %L388
L391:
  store ptr null, ptr %t295
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t327)
          to label %L392 unwind label %L387
L392:
  br label %L388
L387:
  %t329 = landingpad { ptr, i32 }
          cleanup
  br label %L386
L385:
  store i8 1, ptr @__finalize_failed
  br label %L388
L389:
  %t330 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t331 = icmp ne i8 %t330, 0
  br i1 %t331, label %L393, label %L394, !prof !0
L393:
  %t332 = ptrtoint ptr @__exc.program_error to i64
  %t333 = inttoptr i64 %t332 to ptr
  store ptr %t333, ptr @__current_exception  ; a Finalize propagated an exception
  %t334 = load ptr, ptr @__pending_detail
  store ptr %t334, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L347
L394:
  br label %L349
L352:
  br label %L349
  ; -- END IF
L349:
  br label %L395
L348:
  %t335 = landingpad { ptr, i32 }
          cleanup
  br label %L347
L346:
  br label %L339  ; reraise into the enclosing frame
L395:
  ; -- normal exit: leave the protected frame
  br label %L336
L340:
  %t336 = landingpad { ptr, i32 }
          cleanup
  br label %L339
L338:
  ; -- EXCEPTION handler entry (L338)
  %t337 = call i64 @__ada_current_exception()
  %t338 = ptrtoint ptr @__exc.abort to i64
  %t339 = icmp eq i64 %t337, %t338
  br i1 %t339, label %L396, label %L397, !prof !0
L397:
  ; [sparrow-open_telemetry.adb:249:15]
  %t340 = getelementptr i8, ptr %occurrence_s12846, i64 0
  call void @llvm.memset.p0.i64(ptr %t340, i8 0, i64 20, i1 false)  ; cleared up to TEXT
  call void @__ada_occurrence_capture(ptr %occurrence_s12846)  ; the occurrence this handler handles
  store i32 0, ptr %t342
  %t343 = call ptr @__ada_master_current()
  store ptr %t343, ptr %t344
  br label %L398
L400:
  %t345 = load ptr, ptr %t344
  call void @__ada_master_unwind(ptr %t345)
  br label %L399
L398:
  ; [sparrow-open_telemetry.adb:250:13]
  ; ASSIGN Problem :=
  ; apply To_Str_Unbound (function)
  ; apply To_Str (function)
  ; apply EXCEPTION_MESSAGE (function)
  %t348 = invoke {ptr, ptr} @__ada_exception_message(ptr %occurrence_s12846)
          to label %L402 unwind label %L401
L402:
  %t349 = invoke {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t348)
          to label %L403 unwind label %L401
L403:
  %t350 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t349)
          to label %L404 unwind label %L401
L404:
  store ptr %t350, ptr %t351
  store i32 1, ptr %t342
  %t353 = call ptr @__ada_master_current()
  store ptr %t353, ptr %t354
  br label %L405
L407:
  %t355 = load ptr, ptr %t354
  call void @__ada_master_unwind(ptr %t355)
  br label %L406
L405:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %problem_s12845)
          to label %L409 unwind label %L408
L409:
  call void @llvm.memcpy.p0.p0.i64(ptr %problem_s12845, ptr %t350, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %problem_s12845)
          to label %L410 unwind label %L408
L410:
  br label %L411
L408:
  %t356 = landingpad { ptr, i32 }
          cleanup
  br label %L407
L406:
  store i8 1, ptr @__finalize_failed
  br label %L411
L411:
  %t357 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t358 = icmp ne i8 %t357, 0
  br i1 %t358, label %L412, label %L413, !prof !0
L412:
  %t359 = ptrtoint ptr @__exc.program_error to i64
  %t360 = inttoptr i64 %t359 to ptr
  store ptr %t360, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t361 = load ptr, ptr @__pending_detail
  store ptr %t361, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L400
L413:
  br label %L414
L401:
  %t362 = landingpad { ptr, i32 }
          cleanup
  br label %L400
L399:
  %t363 = call i64 @__ada_current_exception()
  %t364 = load ptr, ptr @__reported_detail
  %t365 = call ptr @__ada_master_current()
  store ptr %t365, ptr %t366
  br label %L415
L417:
  %t367 = load ptr, ptr %t366
  call void @__ada_master_unwind(ptr %t367)
  br label %L416
L415:
  br label %L419
L419:
  %t368 = load i32, ptr %t342
  switch i32 %t368, label %L420 [ i32 1, label %L421 ]
L421:
  store i32 0, ptr %t342
  %t369 = load ptr, ptr %t351
  %t370 = icmp ne ptr %t369, null
  br i1 %t370, label %L422, label %L419
L422:
  store ptr null, ptr %t351
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t369)
          to label %L423 unwind label %L418
L423:
  br label %L419
L418:
  %t371 = landingpad { ptr, i32 }
          cleanup
  br label %L417
L416:
  store i8 1, ptr @__finalize_failed
  br label %L419
L420:
  %t372 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t373 = icmp ne i8 %t372, 0
  br i1 %t373, label %L424, label %L425, !prof !0
L424:
  %t374 = ptrtoint ptr @__exc.program_error to i64
  %t375 = inttoptr i64 %t374 to ptr
  store ptr %t375, ptr @__current_exception  ; a Finalize propagated an exception
  %t376 = load ptr, ptr @__pending_detail
  store ptr %t376, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L425:
  store ptr %t364, ptr @__pending_detail  ; its message goes on too
  %t377 = inttoptr i64 %t363 to ptr
  store ptr %t377, ptr @__current_exception  ; propagates after finalization
  %t378 = load ptr, ptr @__pending_detail
  store ptr %t378, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L414:
  %t379 = call ptr @__ada_master_current()
  store ptr %t379, ptr %t380
  br label %L426
L428:
  %t381 = load ptr, ptr %t380
  call void @__ada_master_unwind(ptr %t381)
  br label %L427
L426:
  br label %L430
L430:
  %t382 = load i32, ptr %t342
  switch i32 %t382, label %L431 [ i32 1, label %L432 ]
L432:
  store i32 0, ptr %t342
  %t383 = load ptr, ptr %t351
  %t384 = icmp ne ptr %t383, null
  br i1 %t384, label %L433, label %L430
L433:
  store ptr null, ptr %t351
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t383)
          to label %L434 unwind label %L429
L434:
  br label %L430
L429:
  %t385 = landingpad { ptr, i32 }
          cleanup
  br label %L428
L427:
  store i8 1, ptr @__finalize_failed
  br label %L430
L431:
  %t386 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t387 = icmp ne i8 %t386, 0
  br i1 %t387, label %L435, label %L436, !prof !0
L435:
  %t388 = ptrtoint ptr @__exc.program_error to i64
  %t389 = inttoptr i64 %t388 to ptr
  store ptr %t389, ptr @__current_exception  ; a Finalize propagated an exception
  %t390 = load ptr, ptr @__pending_detail
  store ptr %t390, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L436:
  br label %L336
L396:
  br label %L280  ; reraise into the enclosing frame
L336:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.204
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-open_telemetry.adb:252:7]
  ; CALL Free
  ; apply Free (procedure)
  invoke void @sparrow__buffers__free_s2642611327(ptr %text_s12843)
          to label %L437 unwind label %L281
L437:
  ; [sparrow-open_telemetry.adb:254:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t394 = invoke i32 @sparrow__strings__length_s4131204560(ptr %problem_s12845)
          to label %L439 unwind label %L281
L439:
  %t395 = add i32 0, 0
  %t396 = icmp eq i32 %t394, %t395
  %t397 = zext i1 %t396 to i8
  %t398 = icmp ne i8 %t397, 0
  br i1 %t398, label %L440, label %L441  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L440:
  ; [sparrow-open_telemetry.adb:255:10]
  ; CALL Add
  ; apply Add (procedure)
  %t401 = load {ptr, ptr}, ptr %items_s12842
  %a.bounds.402 = extractvalue {ptr, ptr} %t401, 1
  %a1.first.addr.403 = getelementptr inbounds i32, ptr %a.bounds.402, i32 0
  %a1.first.404 = load i32, ptr %a1.first.addr.403
  %a1.last.addr.405 = getelementptr inbounds i32, ptr %a.bounds.402, i32 1
  %a1.last.406 = load i32, ptr %a1.last.addr.405
  %t407 = sext i32 %a1.first.404 to i64
  %t408 = sext i32 %a1.last.406 to i64
  %t409 = sub i64 %t408, %t407
  %t410 = add i64 %t409, 1
  %t411 = icmp sgt i64 %t407, %t408
  %t412 = select i1 %t411, i64 0, i64 %t410
  %t415 = sext i32 0 to i64
  %t416 = sext i32 2147483647 to i64
  %t417 = icmp sge i64 %t412, %t415
  %t418 = icmp sle i64 %t412, %t416
  %t419 = and i1 %t417, %t418
  br i1 %t419, label %L443, label %L442, !prof !1
L442:
  %t420 = ptrtoint ptr @__exc.constraint_error to i64
  %t421 = inttoptr i64 %t420 to ptr
  store ptr %t421, ptr @__current_exception  ; bound check
  %t422 = load ptr, ptr @__pending_detail
  store ptr %t422, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L443:
  %t423 = trunc i64 %t412 to i32
  invoke void @sparrow__metrics__add_s3350884508(ptr @sparrow__open_telemetry__exported, i32 %t423)
          to label %L444 unwind label %L281
L444:
  ; [sparrow-open_telemetry.adb:256:10]
  ; IF statement
  ; -- evaluate condition
  %t424 = load i8, ptr @sparrow__open_telemetry__failing
  %t425 = icmp ne i8 %t424, 0
  br i1 %t425, label %L446, label %L447  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L446:
  ; [sparrow-open_telemetry.adb:257:13]
  ; CALL Info
  ; apply Info (procedure)
  %t426 = getelementptr [24 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.427 = insertvalue {ptr, ptr} undef, ptr %t426, 0
  %fat.428 = insertvalue {ptr, ptr} %fat.data.427, ptr @.bnd37, 1
  ; apply Field (function)
  %t429 = getelementptr [8 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.430 = insertvalue {ptr, ptr} undef, ptr %t429, 0
  %fat.431 = insertvalue {ptr, ptr} %fat.data.430, ptr @.bnd38, 1
  ; apply To_Str (function)
  %t433 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @sparrow__open_telemetry__url)
          to label %L448 unwind label %L281
L448:
  %t434 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.431, {ptr, ptr} %t433)
          to label %L449 unwind label %L281
L449:
  %t435 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t436 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t437 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t438 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t439 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__info_s3689801159({ptr, ptr} %fat.428, {ptr, ptr} %t434, {ptr, ptr} %t435, {ptr, ptr} %t436, {ptr, ptr} %t437, {ptr, ptr} %t438, {ptr, ptr} %t439)
          to label %L450 unwind label %L281
L450:
  ; [sparrow-open_telemetry.adb:258:13]
  ; ASSIGN Failing :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr @sparrow__open_telemetry__failing  ; assignment
  br label %L445
L447:
  br label %L445
  ; -- END IF
L445:
  br label %L438
L441:
  ; -- ELSE branch
  ; [sparrow-open_telemetry.adb:261:10]
  ; CALL Add
  ; apply Add (procedure)
  %t444 = load {ptr, ptr}, ptr %items_s12842
  %a.bounds.445 = extractvalue {ptr, ptr} %t444, 1
  %a1.first.addr.446 = getelementptr inbounds i32, ptr %a.bounds.445, i32 0
  %a1.first.447 = load i32, ptr %a1.first.addr.446
  %a1.last.addr.448 = getelementptr inbounds i32, ptr %a.bounds.445, i32 1
  %a1.last.449 = load i32, ptr %a1.last.addr.448
  %t450 = sext i32 %a1.first.447 to i64
  %t451 = sext i32 %a1.last.449 to i64
  %t452 = sub i64 %t451, %t450
  %t453 = add i64 %t452, 1
  %t454 = icmp sgt i64 %t450, %t451
  %t455 = select i1 %t454, i64 0, i64 %t453
  %t458 = sext i32 0 to i64
  %t459 = sext i32 2147483647 to i64
  %t460 = icmp sge i64 %t455, %t458
  %t461 = icmp sle i64 %t455, %t459
  %t462 = and i1 %t460, %t461
  br i1 %t462, label %L452, label %L451, !prof !1
L451:
  %t463 = ptrtoint ptr @__exc.constraint_error to i64
  %t464 = inttoptr i64 %t463 to ptr
  store ptr %t464, ptr @__current_exception  ; bound check
  %t465 = load ptr, ptr @__pending_detail
  store ptr %t465, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L280
L452:
  %t466 = trunc i64 %t455 to i32
  invoke void @sparrow__metrics__add_s3350884508(ptr @sparrow__open_telemetry__dropped_failed, i32 %t466)
          to label %L453 unwind label %L281
L453:
  ; [sparrow-open_telemetry.adb:262:10]
  ; IF statement
  ; -- evaluate condition
  %t467 = load i8, ptr @sparrow__open_telemetry__failing
  %t469 = icmp ne i8 %t467, 0
  %t470 = xor i1 %t469, 1
  %t468 = zext i1 %t470 to i8
  %t471 = icmp ne i8 %t468, 0
  br i1 %t471, label %L455, label %L456  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L455:
  ; [sparrow-open_telemetry.adb:263:13]
  ; CALL Warning
  ; apply Warning (procedure)
  %t472 = getelementptr [53 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.473 = insertvalue {ptr, ptr} undef, ptr %t472, 0
  %fat.474 = insertvalue {ptr, ptr} %fat.data.473, ptr @.bnd39, 1
  ; apply Field (function)
  %t475 = getelementptr [8 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.476 = insertvalue {ptr, ptr} undef, ptr %t475, 0
  %fat.477 = insertvalue {ptr, ptr} %fat.data.476, ptr @.bnd40, 1
  ; apply To_Str (function)
  %t479 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @sparrow__open_telemetry__url)
          to label %L457 unwind label %L281
L457:
  %t480 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.477, {ptr, ptr} %t479)
          to label %L458 unwind label %L281
L458:
  ; apply Field (function)
  %t481 = getelementptr [5 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.482 = insertvalue {ptr, ptr} undef, ptr %t481, 0
  %fat.483 = insertvalue {ptr, ptr} %fat.data.482, ptr @.bnd41, 1
  ; apply To_Str (function)
  %t485 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %problem_s12845)
          to label %L459 unwind label %L281
L459:
  %t486 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.483, {ptr, ptr} %t485)
          to label %L460 unwind label %L281
L460:
  %t487 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t488 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t489 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t490 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__warning_s3689801159({ptr, ptr} %fat.474, {ptr, ptr} %t480, {ptr, ptr} %t486, {ptr, ptr} %t487, {ptr, ptr} %t488, {ptr, ptr} %t489, {ptr, ptr} %t490)
          to label %L461 unwind label %L281
L461:
  ; [sparrow-open_telemetry.adb:265:13]
  ; ASSIGN Failing :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr @sparrow__open_telemetry__failing  ; assignment
  br label %L454
L456:
  br label %L454
  ; -- END IF
L454:
  br label %L438
  ; -- END IF
L438:
  br label %L462
L281:
  %t493 = landingpad { ptr, i32 }
          cleanup
  br label %L280
L279:
  %t494 = call i64 @__ada_current_exception()
  %t495 = load ptr, ptr @__reported_detail
  %t496 = call ptr @__ada_master_current()
  store ptr %t496, ptr %t497
  br label %L463
L465:
  %t498 = load ptr, ptr %t497
  call void @__ada_master_unwind(ptr %t498)
  br label %L464
L463:
  br label %L467
L467:
  %t499 = load i32, ptr %t7
  switch i32 %t499, label %L468 [ i32 1, label %L469 i32 2, label %L470 ]
L470:
  store i32 1, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %problem_s12845)
          to label %L471 unwind label %L466
L471:
  br label %L467
L469:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12844)
          to label %L472 unwind label %L466
L472:
  br label %L467
L466:
  %t504 = landingpad { ptr, i32 }
          cleanup
  br label %L465
L464:
  store i8 1, ptr @__finalize_failed
  br label %L467
L468:
  %t505 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t506 = icmp ne i8 %t505, 0
  br i1 %t506, label %L473, label %L474, !prof !0
L473:
  br label %L475
L475:
  %t507 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t507)  ; a Finalize propagated an exception
  unreachable
L474:
  store ptr %t495, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t494)  ; propagates after finalization
  unreachable
L462:
  %t508 = call ptr @__ada_master_current()
  store ptr %t508, ptr %t509
  br label %L476
L478:
  %t510 = load ptr, ptr %t509
  call void @__ada_master_unwind(ptr %t510)
  br label %L477
L476:
  br label %L480
L480:
  %t511 = load i32, ptr %t7
  switch i32 %t511, label %L481 [ i32 1, label %L482 i32 2, label %L483 ]
L483:
  store i32 1, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %problem_s12845)
          to label %L484 unwind label %L479
L484:
  br label %L480
L482:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12844)
          to label %L485 unwind label %L479
L485:
  br label %L480
L479:
  %t516 = landingpad { ptr, i32 }
          cleanup
  br label %L478
L477:
  store i8 1, ptr @__finalize_failed
  br label %L480
L481:
  %t517 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t518 = icmp ne i8 %t517, 0
  br i1 %t518, label %L486, label %L487, !prof !0
L486:
  br label %L475  ; a Finalize propagated an exception
L487:
  %ss.mark.held.519 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.519)  ; secondary stack master left
  ret void
}

  ; [sparrow-open_telemetry.adb:270:4]
  ; VAR Batch_Length : i32
@sparrow__open_telemetry__batch_length = global i32 512
; Task spec: Sender (entries registered at runtime)

; Task body: Sender
define ptr @task_sparrow__open_telemetry__sender(ptr %__parent_frame, ptr %__self_tcb) personality ptr @__ada_personality {
entry:
  %t6 = alloca ptr
  %batch_s12849 = alloca {ptr, ptr}
  %t37 = alloca i64  ; element index
  %t46 = alloca [200 x i8]  ; array aggregate
  %t74 = alloca [200 x i8]  ; array aggregate
  %t92 = alloca [200 x i8]  ; array aggregate
  %t121 = alloca [32 x i8]  ; array aggregate
  %t129 = alloca [16 x i8]  ; array aggregate
  %t137 = alloca [16 x i8]  ; array aggregate
  %t147 = alloca [64 x i8]  ; array aggregate
  %count_s12850 = alloca i32
  %t186 = alloca ptr
  %t189 = alloca ptr
  %t218 = alloca {ptr, ptr}  ; by-ref fat ptr for dereferenced actual
  %t220 = alloca i32  ; copy-in/copy-out temp
  %t230 = alloca ptr
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t287 = alloca ptr
  %t297 = alloca ptr
  %t328 = alloca ptr
  %occurrence_s12851 = alloca [220 x i8], align 8  ; record type
  %t379 = alloca ptr
  %t384 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L489, label %L488, !prof !1  ; stack extent probe
L488:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L489
L489:
  %t5 = call ptr @__ada_master_current()
  store ptr %t5, ptr %t6
  br label %L490
L492:
  %t7 = load ptr, ptr %t6
  call void @__ada_master_unwind(ptr %t7)
  br label %L491
L490:
  ; [sparrow-open_telemetry.adb:275:7]
  ; VAR Batch : {ptr, ptr}
  %t9 = load i32, ptr @sparrow__open_telemetry__batch_length
  %t10 = icmp sgt i32 1, %t9
  br i1 %t10, label %L494, label %L495
L495:
  %t13 = icmp sge i32 1, 1
  %t14 = icmp sle i32 1, 2147483647
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L497, label %L496, !prof !1
L496:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  %t17 = inttoptr i64 %t16 to ptr
  store ptr %t17, ptr @__current_exception  ; bound check
  %t18 = load ptr, ptr @__pending_detail
  store ptr %t18, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L497:
  %t21 = icmp sge i32 %t9, 1
  %t22 = icmp sle i32 %t9, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L499, label %L498, !prof !1
L498:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; bound check
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L499:
  br label %L494
L494:
  %t27 = sext i32 1 to i64
  %t28 = sext i32 %t9 to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = mul i64 %t32, 768  ; * element size
  %t34 = add i64 %t33, 8  ; the bounds lead the elements
  %t35 = invoke ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__open_telemetry__span_array_access, i64 %t34)  ; collection pool
          to label %L500 unwind label %L493
L500:
  %t36 = getelementptr i8, ptr %t35, i64 8  ; past the bounds
  call void @llvm.memset.p0.i64(ptr %t36, i8 0, i64 %t33, i1 false)  ; array defaults
  %t39 = icmp uge i64 0, %t32
  br i1 %t39, label %L504, label %L501, !prof !5  ; -> loop.exit / loop.init
L501:
  store i64 0, ptr %t37
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L502
L502:
  %t41 = load i64, ptr %t37
  %t42 = mul i64 %t41, 768
  %t43 = getelementptr i8, ptr %t36, i64 %t42
  %t45 = getelementptr i8, ptr %t43, i64 133  ; Kind default
  store i8 1, ptr %t45
  call void @llvm.memset.p0.i64(ptr %t46, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t49 = icmp ne i32 1, 1
  br i1 %t49, label %L505, label %L506, !prof !0
L505:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  %t51 = inttoptr i64 %t50 to ptr
  store ptr %t51, ptr @__current_exception  ; record component array default does not slide
  %t52 = load ptr, ptr @__pending_detail
  store ptr %t52, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L506:
  %t53 = getelementptr i8, ptr %t43, i64 134  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t53, ptr %t46, i64 200, i1 false)  ; Name default memcpy
  %t54 = add i32 0, 0
  %t57 = icmp sge i32 %t54, 0
  %t58 = icmp sle i32 %t54, 200
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L508, label %L507, !prof !1
L507:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  %t61 = inttoptr i64 %t60 to ptr
  store ptr %t61, ptr @__current_exception  ; bound check
  %t62 = load ptr, ptr @__pending_detail
  store ptr %t62, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L508:
  %t63 = getelementptr i8, ptr %t43, i64 334  ; Name_Length default
  store i32 %t54, ptr %t63
  %t64 = add i32 0, 0
  %t65 = getelementptr i8, ptr %t43, i64 338  ; Started default
  %t66 = sext i32 %t64 to i64
  store i64 %t66, ptr %t65
  %t67 = add i32 0, 0
  %t68 = getelementptr i8, ptr %t43, i64 346  ; Ended default
  %t69 = sext i32 %t67 to i64
  store i64 %t69, ptr %t68
  %t71 = getelementptr i8, ptr %t43, i64 354  ; Failed default
  store i8 0, ptr %t71
  %t73 = getelementptr i8, ptr %t43, i64 355  ; Verb default
  store i8 0, ptr %t73
  call void @llvm.memset.p0.i64(ptr %t74, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t77 = icmp ne i32 1, 1
  br i1 %t77, label %L509, label %L510, !prof !0
L509:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  %t79 = inttoptr i64 %t78 to ptr
  store ptr %t79, ptr @__current_exception  ; record component array default does not slide
  %t80 = load ptr, ptr @__pending_detail
  store ptr %t80, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L510:
  %t81 = getelementptr i8, ptr %t43, i64 356  ; Route default
  call void @llvm.memcpy.p0.p0.i64(ptr %t81, ptr %t74, i64 200, i1 false)  ; Route default memcpy
  %t82 = add i32 0, 0
  %t85 = icmp sge i32 %t82, 0
  %t86 = icmp sle i32 %t82, 200
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L512, label %L511, !prof !1
L511:
  %t88 = ptrtoint ptr @__exc.constraint_error to i64
  %t89 = inttoptr i64 %t88 to ptr
  store ptr %t89, ptr @__current_exception  ; bound check
  %t90 = load ptr, ptr @__pending_detail
  store ptr %t90, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L512:
  %t91 = getelementptr i8, ptr %t43, i64 556  ; Route_Length default
  store i32 %t82, ptr %t91
  call void @llvm.memset.p0.i64(ptr %t92, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t95 = icmp ne i32 1, 1
  br i1 %t95, label %L513, label %L514, !prof !0
L513:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; record component array default does not slide
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L514:
  %t99 = getelementptr i8, ptr %t43, i64 560  ; Path default
  call void @llvm.memcpy.p0.p0.i64(ptr %t99, ptr %t92, i64 200, i1 false)  ; Path default memcpy
  %t100 = add i32 0, 0
  %t103 = icmp sge i32 %t100, 0
  %t104 = icmp sle i32 %t100, 200
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L516, label %L515, !prof !1
L515:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  %t107 = inttoptr i64 %t106 to ptr
  store ptr %t107, ptr @__current_exception  ; bound check
  %t108 = load ptr, ptr @__pending_detail
  store ptr %t108, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L516:
  %t109 = getelementptr i8, ptr %t43, i64 760  ; Path_Length default
  store i32 %t100, ptr %t109
  %t110 = add i32 0, 0
  %t113 = icmp sge i32 %t110, 0
  %t114 = icmp sle i32 %t110, 2147483647
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L518, label %L517, !prof !1
L517:
  %t116 = ptrtoint ptr @__exc.constraint_error to i64
  %t117 = inttoptr i64 %t116 to ptr
  store ptr %t117, ptr @__current_exception  ; bound check
  %t118 = load ptr, ptr @__pending_detail
  store ptr %t118, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L518:
  %t119 = getelementptr i8, ptr %t43, i64 764  ; Status default
  store i32 %t110, ptr %t119
  %t120 = getelementptr i8, ptr %t43, i64 0  ; Trace
  call void @llvm.memset.p0.i64(ptr %t121, i8 48, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t124 = icmp ne i32 1, 1
  br i1 %t124, label %L519, label %L520, !prof !0
L519:
  %t125 = ptrtoint ptr @__exc.constraint_error to i64
  %t126 = inttoptr i64 %t125 to ptr
  store ptr %t126, ptr @__current_exception  ; record component array default does not slide
  %t127 = load ptr, ptr @__pending_detail
  store ptr %t127, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L520:
  %t128 = getelementptr i8, ptr %t120, i64 0  ; Trace_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t128, ptr %t121, i64 32, i1 false)  ; Trace_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t129, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t132 = icmp ne i32 1, 1
  br i1 %t132, label %L521, label %L522, !prof !0
L521:
  %t133 = ptrtoint ptr @__exc.constraint_error to i64
  %t134 = inttoptr i64 %t133 to ptr
  store ptr %t134, ptr @__current_exception  ; record component array default does not slide
  %t135 = load ptr, ptr @__pending_detail
  store ptr %t135, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L522:
  %t136 = getelementptr i8, ptr %t120, i64 32  ; Span_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t136, ptr %t129, i64 16, i1 false)  ; Span_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t137, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t140 = icmp ne i32 1, 1
  br i1 %t140, label %L523, label %L524, !prof !0
L523:
  %t141 = ptrtoint ptr @__exc.constraint_error to i64
  %t142 = inttoptr i64 %t141 to ptr
  store ptr %t142, ptr @__current_exception  ; record component array default does not slide
  %t143 = load ptr, ptr @__pending_detail
  store ptr %t143, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L524:
  %t144 = getelementptr i8, ptr %t120, i64 48  ; Parent_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr %t137, i64 16, i1 false)  ; Parent_Id default memcpy
  %t146 = getelementptr i8, ptr %t120, i64 64  ; Sampled default
  store i8 0, ptr %t146
  call void @llvm.memset.p0.i64(ptr %t147, i8 32, i64 64, i1 false)  ; aggregate components 0 .. 63
  %t150 = icmp ne i32 1, 1
  br i1 %t150, label %L525, label %L526, !prof !0
L525:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; record component array default does not slide
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L526:
  %t154 = getelementptr i8, ptr %t120, i64 65  ; Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t154, ptr %t147, i64 64, i1 false)  ; Id default memcpy
  %t155 = add i32 0, 0
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 64
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L528, label %L527, !prof !1
L527:
  %t161 = ptrtoint ptr @__exc.constraint_error to i64
  %t162 = inttoptr i64 %t161 to ptr
  store ptr %t162, ptr @__current_exception  ; bound check
  %t163 = load ptr, ptr @__pending_detail
  store ptr %t163, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L492
L528:
  %t164 = getelementptr i8, ptr %t120, i64 129  ; Id_Length default
  store i32 %t155, ptr %t164
  br label %L503
L503:
  %t179 = add nuw i64 %t41, 1
  store i64 %t179, ptr %t37
  %t180 = icmp ult i64 %t179, %t32
  br i1 %t180, label %L502, label %L504
L504:
  %a1.first.addr = getelementptr inbounds i32, ptr %t35, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %t35, i32 1
  store i32 %t9, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t35, 1
  store {ptr, ptr} %fat, ptr %batch_s12849
  ; [sparrow-open_telemetry.adb:276:7]
  ; VAR Count : i32
  %__as_slot = getelementptr i8, ptr %__self_tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  store atomic i8 1, ptr %__as_slot release, align 1
  call void @__ada_task_signal(ptr %__self_tcb)
  %t185 = call ptr @__ada_master_current()
  store ptr %t185, ptr %t186
  br label %L530
L532:
  %t187 = load ptr, ptr %t186
  call void @__ada_master_unwind(ptr %t187)
  br label %L531
L530:
  ; -- setup exception handler for statement part
  %t188 = call ptr @__ada_master_current()
  store ptr %t188, ptr %t189
  br label %L535
L537:
  %t190 = load ptr, ptr %t189
  call void @__ada_master_unwind(ptr %t190)
  br label %L536
L535:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-open_telemetry.adb:278:7]
  ; ASSIGN Failing :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr @sparrow__open_telemetry__failing  ; assignment
  ; [sparrow-open_telemetry.adb:279:7]
  ; LOOP (anonymous)
  %iteration.mark.193 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L539
  ; -- loop header (L539)
L539:
  br label %L540
  ; -- loop body (L540)
L540:
  ; [sparrow-open_telemetry.adb:281:13]
  ; CALL Wait_Work
  ; apply Wait_Work (symbol)
  ; Entry call: Wait_Work
  %t195 = call ptr @llvm.stacksave.p0()
  %t196 = inttoptr i64 0 to ptr  ; no parameters
  %t197 = add i32 0, 0  ; static level
  %t198 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t197, ptr %t198 monotonic, align 4  ; the level its bodies read
  %t199 = add i32 0, 0  ; entry index (simple entry)
  %t200 = sext i32 %t199 to i64
  %t202 = fmul double 0x3FF0000000000000, 1.0e6
  %t203 = call i64 @llvm.fptosi.sat.i64.f64(double %t202)
  %t204 = call i64 @__ada_deadline(i64 %t203)
  %t205 = invoke i8 @__ada_prot_entry_call(ptr @sparrow__open_telemetry__queue, i64 %t200, ptr %t196, i64 %t204)
          to label %L542 unwind label %L538
L542:
  %t206 = getelementptr i8, ptr %__self_tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t207 = load atomic i8, ptr %t206 monotonic, align 1
  %t208 = icmp ne i8 %t207, 0
  br i1 %t208, label %L529, label %L543, !prof !0
L543:
  call void @llvm.stackrestore.p0(ptr %t195)
  %t209 = icmp ne i8 %t205, 0
  br i1 %t209, label %L545, label %L546
L545:
  br label %L544
L546:
  br label %L544
L544:
  ; [sparrow-open_telemetry.adb:285:10]
  ; LOOP (anonymous)
  %iteration.mark.210 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L547
  ; -- loop header (L547)
L547:
  br label %L548
  ; -- loop body (L548)
L548:
  ; [sparrow-open_telemetry.adb:286:13]
  ; CALL Take
  ; apply Take (procedure)
  %t211 = load {ptr, ptr}, ptr %batch_s12849
  %a.data = extractvalue {ptr, ptr} %t211, 0
  %t213 = icmp eq ptr %a.data, null
  br i1 %t213, label %L550, label %L551, !prof !0
L550:
  %t214 = ptrtoint ptr @__exc.constraint_error to i64
  %t215 = inttoptr i64 %t214 to ptr
  store ptr %t215, ptr @__current_exception  ; access check (null dereference)
  %t216 = load ptr, ptr @__pending_detail
  store ptr %t216, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L537
L551:
  %a.data.217 = extractvalue {ptr, ptr} %t211, 0
  store {ptr, ptr} %t211, ptr %t218
  %t221 = load i32, ptr %count_s12850
  store i32 %t221, ptr %t220  ; copy-in
  %t222 = load i1, ptr @sparrow__open_telemetry__queue__take_s2619087939.elab  ; access-before-elaboration flag of Take
  br i1 %t222, label %L553, label %L552, !prof !1
L552:
  %t223 = ptrtoint ptr @__exc.program_error to i64
  %t224 = inttoptr i64 %t223 to ptr
  store ptr %t224, ptr @__current_exception  ; subprogram body not yet elaborated
  %t225 = load ptr, ptr @__pending_detail
  store ptr %t225, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L537
L553:
  %t227 = add i32 0, 0  ; static level
  %t228 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t227, ptr %t228 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t229 = call ptr @__ada_master_current()
  store ptr %t229, ptr %t230
  br label %L555
L557:
  %t231 = load ptr, ptr %t230
  call void @__ada_master_unwind(ptr %t231)
  br label %L556
L555:
  invoke void @sparrow__open_telemetry__queue__take_s2619087939(ptr @sparrow__open_telemetry__queue, ptr %t218, ptr %t220)
          to label %L559 unwind label %L558
L559:
  %t232 = load i32, ptr %t220  ; copy-out
  %t235 = icmp sge i32 %t232, 0
  %t236 = icmp sle i32 %t232, 2147483647
  %t237 = and i1 %t235, %t236
  br i1 %t237, label %L561, label %L560, !prof !1
L560:
  %t238 = ptrtoint ptr @__exc.constraint_error to i64
  %t239 = inttoptr i64 %t238 to ptr
  store ptr %t239, ptr @__current_exception  ; bound check
  %t240 = load ptr, ptr @__pending_detail
  store ptr %t240, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L557
L561:
  store i32 %t232, ptr %count_s12850  ; OUT param copy-back
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L554
L558:
  %t241 = landingpad { ptr, i32 }
          cleanup
  br label %L557
L556:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L537  ; reraise into the enclosing frame
L554:
  ; [sparrow-open_telemetry.adb:287:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t242 = load i32, ptr %count_s12850
  %t243 = add i32 0, 0
  %t244 = icmp eq i32 %t242, %t243
  %t245 = zext i1 %t244 to i8
  %t246 = icmp ne i8 %t245, 0
  br i1 %t246, label %L549, label %L562
L562:
  ; [sparrow-open_telemetry.adb:288:13]
  ; CALL Send
  ; apply Send (procedure)
  ; apply Batch (symbol)
  %t247 = load {ptr, ptr}, ptr %batch_s12849
  %a.data.248 = extractvalue {ptr, ptr} %t247, 0
  %a.bounds = extractvalue {ptr, ptr} %t247, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.252
  %t254 = icmp eq ptr %a.data.248, null
  br i1 %t254, label %L563, label %L564, !prof !0
L563:
  %t255 = ptrtoint ptr @__exc.constraint_error to i64
  %t256 = inttoptr i64 %t255 to ptr
  store ptr %t256, ptr @__current_exception  ; access check (null dereference)
  %t257 = load ptr, ptr @__pending_detail
  store ptr %t257, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L537
L564:
  %t258 = add i32 0, 1
  %t259 = load i32, ptr %count_s12850
  %t260 = icmp slt i32 %t258, %a1.first
  %t261 = icmp sgt i32 %t258, %a1.last
  %t262 = or i1 %t260, %t261
  %t263 = icmp slt i32 %t259, %a1.first
  %t264 = or i1 %t262, %t263
  %t265 = icmp sgt i32 %t259, %a1.last
  %t266 = or i1 %t264, %t265
  %t267 = icmp sle i32 %t258, %t259
  %t268 = and i1 %t266, %t267
  br i1 %t268, label %L565, label %L566, !prof !0
L565:
  %t269 = ptrtoint ptr @__exc.constraint_error to i64
  %t270 = inttoptr i64 %t269 to ptr
  store ptr %t270, ptr @__current_exception  ; slice bound outside array
  %t271 = load ptr, ptr @__pending_detail
  store ptr %t271, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L537
L566:
  %t272 = sub i32 %t258, %a1.first
  %slice.data = getelementptr inbounds [768 x i8], ptr %a.data.248, i32 %t272  ; &A (slice'FIRST)
  %a1.first.addr.275 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t258, ptr %a1.first.addr.275
  %a1.last.addr.276 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t259, ptr %a1.last.addr.276
  %fat.data.277 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.278 = insertvalue {ptr, ptr} %fat.data.277, ptr %a.bounds.slot, 1
  invoke void @sparrow__open_telemetry__send_s3595733618({ptr, ptr} %fat.278)
          to label %L567 unwind label %L538
L567:
  ; -- back to loop header
  br label %L547
  ; -- END LOOP (L549)
L549:
  ; [sparrow-open_telemetry.adb:290:10]
  ; CALL Done_Sending
  ; apply Done_Sending (procedure)
  %t279 = load i1, ptr @sparrow__open_telemetry__queue__done_sending_s3825267641.elab  ; access-before-elaboration flag of Done_Sending
  br i1 %t279, label %L569, label %L568, !prof !1
L568:
  %t280 = ptrtoint ptr @__exc.program_error to i64
  %t281 = inttoptr i64 %t280 to ptr
  store ptr %t281, ptr @__current_exception  ; subprogram body not yet elaborated
  %t282 = load ptr, ptr @__pending_detail
  store ptr %t282, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L537
L569:
  %t284 = add i32 0, 0  ; static level
  %t285 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t284, ptr %t285 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t286 = call ptr @__ada_master_current()
  store ptr %t286, ptr %t287
  br label %L571
L573:
  %t288 = load ptr, ptr %t287
  call void @__ada_master_unwind(ptr %t288)
  br label %L572
L571:
  call void @sparrow__open_telemetry__queue__done_sending_s3825267641(ptr @sparrow__open_telemetry__queue)
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L570
L572:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L537  ; reraise into the enclosing frame
L570:
  ; [sparrow-open_telemetry.adb:291:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t289 = load i1, ptr @sparrow__open_telemetry__queue__finished_s2215151940.elab  ; access-before-elaboration flag of Finished
  br i1 %t289, label %L576, label %L575, !prof !1
L575:
  %t290 = ptrtoint ptr @__exc.program_error to i64
  %t291 = inttoptr i64 %t290 to ptr
  store ptr %t291, ptr @__current_exception  ; subprogram body not yet elaborated
  %t292 = load ptr, ptr @__pending_detail
  store ptr %t292, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L537
L576:
  %t294 = add i32 0, 0  ; static level
  %t295 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t294, ptr %t295 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr @sparrow__open_telemetry__queue)
  %t296 = call ptr @__ada_master_current()
  store ptr %t296, ptr %t297
  br label %L578
L580:
  %t298 = load ptr, ptr %t297
  call void @__ada_master_unwind(ptr %t298)
  br label %L579
L578:
  %t299 = call i8 @sparrow__open_telemetry__queue__finished_s2215151940(ptr @sparrow__open_telemetry__queue)
  call void @__ada_prot_unlock_shared(ptr @sparrow__open_telemetry__queue)
  br label %L577
L579:
  call void @__ada_prot_unlock_shared(ptr @sparrow__open_telemetry__queue)
  br label %L537  ; reraise into the enclosing frame
L577:
  %t300 = icmp ne i8 %t299, 0
  br i1 %t300, label %L541, label %L582
L582:
  ; -- back to loop header
  br label %L539
  ; -- END LOOP (L541)
L541:
  ; [sparrow-open_telemetry.adb:293:7]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.302 = load {ptr, ptr}, ptr %batch_s12849
  %a.data.303 = extractvalue {ptr, ptr} %fat.302, 0
  %t304 = icmp eq ptr %a.data.303, null
  br i1 %t304, label %L583, label %L584
L584:
  %a.bounds.305 = extractvalue {ptr, ptr} %fat.302, 1
  %a1.first.addr.306 = getelementptr inbounds i32, ptr %a.bounds.305, i32 0
  %a1.first.307 = load i32, ptr %a1.first.addr.306
  %a1.last.addr.308 = getelementptr inbounds i32, ptr %a.bounds.305, i32 1
  %a1.last.309 = load i32, ptr %a1.last.addr.308
  %t310 = sext i32 %a1.first.307 to i64
  %t311 = sext i32 %a1.last.309 to i64
  %t312 = sub i64 %t311, %t310
  %t313 = add i64 %t312, 1
  %t314 = icmp sgt i64 %t310, %t311
  %t315 = select i1 %t314, i64 0, i64 %t313
  %t316 = icmp slt i64 %t315, 0
  %t317 = select i1 %t316, i64 0, i64 %t315
  %t318 = mul i64 %t317, 768  ; * element size
  %t319 = add i64 %t318, 8  ; and the bounds before them
  invoke void @__ada_pool_free (ptr @__ada_pool.sparrow__open_telemetry__span_array_access, ptr %a.bounds.305, i64 %t319)
          to label %L585 unwind label %L538
L585:
  br label %L583
L583:
  store {ptr, ptr} zeroinitializer, ptr %batch_s12849
  ; [sparrow-open_telemetry.adb:294:7]
  ; CALL Sender_Ended
  ; apply Sender_Ended (procedure)
  %t320 = load i1, ptr @sparrow__open_telemetry__queue__sender_ended_s3825267641.elab  ; access-before-elaboration flag of Sender_Ended
  br i1 %t320, label %L587, label %L586, !prof !1
L586:
  %t321 = ptrtoint ptr @__exc.program_error to i64
  %t322 = inttoptr i64 %t321 to ptr
  store ptr %t322, ptr @__current_exception  ; subprogram body not yet elaborated
  %t323 = load ptr, ptr @__pending_detail
  store ptr %t323, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L537
L587:
  %t325 = add i32 0, 0  ; static level
  %t326 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t325, ptr %t326 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t327 = call ptr @__ada_master_current()
  store ptr %t327, ptr %t328
  br label %L589
L591:
  %t329 = load ptr, ptr %t328
  call void @__ada_master_unwind(ptr %t329)
  br label %L590
L589:
  invoke void @sparrow__open_telemetry__queue__sender_ended_s3825267641(ptr @sparrow__open_telemetry__queue)
          to label %L593 unwind label %L592
L593:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L588
L592:
  %t330 = landingpad { ptr, i32 }
          cleanup
  br label %L591
L590:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L537  ; reraise into the enclosing frame
L588:
  ; -- normal exit: leave the protected frame
  br label %L534
L538:
  %t331 = landingpad { ptr, i32 }
          cleanup
  br label %L537
L536:
  ; -- EXCEPTION handler entry (L536)
  %t332 = call i64 @__ada_current_exception()
  %t333 = ptrtoint ptr @__exc.abort to i64
  %t334 = icmp eq i64 %t332, %t333
  br i1 %t334, label %L594, label %L595, !prof !0
L595:
  ; [sparrow-open_telemetry.adb:296:12]
  %t335 = getelementptr i8, ptr %occurrence_s12851, i64 0
  call void @llvm.memset.p0.i64(ptr %t335, i8 0, i64 20, i1 false)  ; cleared up to TEXT
  call void @__ada_occurrence_capture(ptr %occurrence_s12851)  ; the occurrence this handler handles
  ; [sparrow-open_telemetry.adb:297:10]
  ; CALL Error
  ; apply Error (procedure)
  %t337 = getelementptr [20 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.338 = insertvalue {ptr, ptr} undef, ptr %t337, 0
  %fat.339 = insertvalue {ptr, ptr} %fat.data.338, ptr @.bnd42, 1
  ; apply Field (function)
  %t340 = getelementptr [5 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.341 = insertvalue {ptr, ptr} undef, ptr %t340, 0
  %fat.342 = insertvalue {ptr, ptr} %fat.data.341, ptr @.bnd43, 1
  ; apply To_Str (function)
  ; apply EXCEPTION_INFORMATION (function)
  %t344 = invoke {ptr, ptr} @__ada_exception_information(ptr %occurrence_s12851)
          to label %L596 unwind label %L533
L596:
  %t345 = invoke {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t344)
          to label %L597 unwind label %L533
L597:
  %t346 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.342, {ptr, ptr} %t345)
          to label %L598 unwind label %L533
L598:
  %t347 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t348 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t349 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t350 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t351 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__error_s3689801159({ptr, ptr} %fat.339, {ptr, ptr} %t346, {ptr, ptr} %t347, {ptr, ptr} %t348, {ptr, ptr} %t349, {ptr, ptr} %t350, {ptr, ptr} %t351)
          to label %L599 unwind label %L533
L599:
  ; [sparrow-open_telemetry.adb:298:10]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.353 = load {ptr, ptr}, ptr %batch_s12849
  %a.data.354 = extractvalue {ptr, ptr} %fat.353, 0
  %t355 = icmp eq ptr %a.data.354, null
  br i1 %t355, label %L600, label %L601
L601:
  %a.bounds.356 = extractvalue {ptr, ptr} %fat.353, 1
  %a1.first.addr.357 = getelementptr inbounds i32, ptr %a.bounds.356, i32 0
  %a1.first.358 = load i32, ptr %a1.first.addr.357
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.356, i32 1
  %a1.last.360 = load i32, ptr %a1.last.addr.359
  %t361 = sext i32 %a1.first.358 to i64
  %t362 = sext i32 %a1.last.360 to i64
  %t363 = sub i64 %t362, %t361
  %t364 = add i64 %t363, 1
  %t365 = icmp sgt i64 %t361, %t362
  %t366 = select i1 %t365, i64 0, i64 %t364
  %t367 = icmp slt i64 %t366, 0
  %t368 = select i1 %t367, i64 0, i64 %t366
  %t369 = mul i64 %t368, 768  ; * element size
  %t370 = add i64 %t369, 8  ; and the bounds before them
  invoke void @__ada_pool_free (ptr @__ada_pool.sparrow__open_telemetry__span_array_access, ptr %a.bounds.356, i64 %t370)
          to label %L602 unwind label %L533
L602:
  br label %L600
L600:
  store {ptr, ptr} zeroinitializer, ptr %batch_s12849
  ; [sparrow-open_telemetry.adb:299:10]
  ; CALL Sender_Ended
  ; apply Sender_Ended (procedure)
  %t371 = load i1, ptr @sparrow__open_telemetry__queue__sender_ended_s3825267641.elab  ; access-before-elaboration flag of Sender_Ended
  br i1 %t371, label %L604, label %L603, !prof !1
L603:
  %t372 = ptrtoint ptr @__exc.program_error to i64
  %t373 = inttoptr i64 %t372 to ptr
  store ptr %t373, ptr @__current_exception  ; subprogram body not yet elaborated
  %t374 = load ptr, ptr @__pending_detail
  store ptr %t374, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L604:
  %t376 = add i32 0, 0  ; static level
  %t377 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t376, ptr %t377 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t378 = call ptr @__ada_master_current()
  store ptr %t378, ptr %t379
  br label %L606
L608:
  %t380 = load ptr, ptr %t379
  call void @__ada_master_unwind(ptr %t380)
  br label %L607
L606:
  invoke void @sparrow__open_telemetry__queue__sender_ended_s3825267641(ptr @sparrow__open_telemetry__queue)
          to label %L610 unwind label %L609
L610:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L605
L609:
  %t381 = landingpad { ptr, i32 }
          cleanup
  br label %L608
L607:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L532  ; reraise into the enclosing frame
L605:
  br label %L534
L594:
  br label %L534
L534:
  br label %L529
L533:
  %t382 = landingpad { ptr, i32 }
          cleanup
  br label %L532
L531:
  br label %L529
L529:
  call void @__ada_rt_lock()
  call void @__ada_task_complete(ptr %__self_tcb, i8 0)
  call void @__ada_rt_unlock()
  %t383 = call ptr @__ada_master_current()
  store ptr %t383, ptr %t384
  br label %L611
L613:
  %t385 = load ptr, ptr %t384
  call void @__ada_master_unwind(ptr %t385)
  br label %L612
L611:
  br label %L615
L612:
  br label %L615
L615:
  ret ptr null
L493:
  %t386 = landingpad { ptr, i32 }
          cleanup
  br label %L492
L491:
  %__as_slot.h = getelementptr i8, ptr %__self_tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  %__as_cur = load atomic i8, ptr %__as_slot.h acquire, align 1
  %__as_unset = icmp eq i8 %__as_cur, 0
  %__as_new = select i1 %__as_unset, i8 2, i8 %__as_cur
  store atomic i8 %__as_new, ptr %__as_slot.h release, align 1
  call void @__ada_task_signal(ptr %__self_tcb)
  ret ptr null
}

  ; [sparrow-open_telemetry.adb:305:4]
  ; VAR Running : ptr
@sparrow__open_telemetry__running = global ptr null, align 8

; ============================================================
; PROCEDURE Start
  ; [sparrow-open_telemetry.adb:309:4]
; ============================================================
define void @sparrow__open_telemetry__start_s2379651875({ptr, ptr} %p0, {ptr, ptr} %p1, double %p2, {ptr, ptr} %p3, i32 %p4, i32 %p5) personality ptr @__ada_personality {
entry:
  %service_s12858 = alloca {ptr, ptr}
  %endpoint_s12859 = alloca {ptr, ptr}
  %sample_ratio_s12860 = alloca double
  %headers_s12861 = alloca {ptr, ptr}
  %queue_limit_s12862 = alloca i32
  %batch_size_s12863 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t14 = alloca ptr  ; anonymous object
  store ptr null, ptr %t14
  %t17 = alloca ptr
  %t29 = alloca ptr
  %t39 = alloca ptr
  %t47 = alloca i32  ; finalization cursor
  %t49 = alloca ptr
  %t54 = alloca ptr  ; anonymous object
  store ptr null, ptr %t54
  %t57 = alloca ptr
  %t69 = alloca ptr
  %t78 = alloca ptr
  %t86 = alloca i32  ; finalization cursor
  %t88 = alloca ptr
  %t93 = alloca ptr  ; anonymous object
  store ptr null, ptr %t93
  %t96 = alloca ptr
  %t108 = alloca ptr
  %t117 = alloca ptr
  %t134 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L617, label %L616, !prof !1  ; stack extent probe
L616:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L617
L617:
  store {ptr, ptr} %p0, ptr %service_s12858
  store {ptr, ptr} %p1, ptr %endpoint_s12859
  store double %p2, ptr %sample_ratio_s12860
  store {ptr, ptr} %p3, ptr %headers_s12861
  store i32 %p4, ptr %queue_limit_s12862
  store i32 %p5, ptr %batch_size_s12863
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-open_telemetry.adb:317:7]
  ; CALL Stop
  ; apply Stop (procedure)
  call void @sparrow__open_telemetry__stop_s3825267641()
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L618
L620:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L619
L618:
  ; [sparrow-open_telemetry.adb:318:7]
  ; ASSIGN Service_Name :=
  ; apply To_Str_Unbound (function)
  %t12 = load {ptr, ptr}, ptr %service_s12858
  %t13 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t12)
          to label %L622 unwind label %L621
L622:
  store ptr %t13, ptr %t14
  store i32 1, ptr %t7
  %t16 = call ptr @__ada_master_current()
  store ptr %t16, ptr %t17
  br label %L623
L625:
  %t18 = load ptr, ptr %t17
  call void @__ada_master_unwind(ptr %t18)
  br label %L624
L623:
  invoke void @sparrow__strings__str_unbound.finalize(ptr @sparrow__open_telemetry__service_name)
          to label %L627 unwind label %L626
L627:
  call void @llvm.memcpy.p0.p0.i64(ptr @sparrow__open_telemetry__service_name, ptr %t13, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr @sparrow__open_telemetry__service_name)
          to label %L628 unwind label %L626
L628:
  br label %L629
L626:
  %t19 = landingpad { ptr, i32 }
          cleanup
  br label %L625
L624:
  store i8 1, ptr @__finalize_failed
  br label %L629
L629:
  %t20 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L630, label %L631, !prof !0
L630:
  %t22 = ptrtoint ptr @__exc.program_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L620
L631:
  br label %L632
L621:
  %t25 = landingpad { ptr, i32 }
          cleanup
  br label %L620
L619:
  %t26 = call i64 @__ada_current_exception()
  %t27 = load ptr, ptr @__reported_detail
  %t28 = call ptr @__ada_master_current()
  store ptr %t28, ptr %t29
  br label %L633
L635:
  %t30 = load ptr, ptr %t29
  call void @__ada_master_unwind(ptr %t30)
  br label %L634
L633:
  br label %L637
L637:
  %t31 = load i32, ptr %t7
  switch i32 %t31, label %L638 [ i32 1, label %L639 ]
L639:
  store i32 0, ptr %t7
  %t32 = load ptr, ptr %t14
  %t33 = icmp ne ptr %t32, null
  br i1 %t33, label %L640, label %L637
L640:
  store ptr null, ptr %t14
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t32)
          to label %L641 unwind label %L636
L641:
  br label %L637
L636:
  %t34 = landingpad { ptr, i32 }
          cleanup
  br label %L635
L634:
  store i8 1, ptr @__finalize_failed
  br label %L637
L638:
  %t35 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L642, label %L643, !prof !0
L642:
  br label %L644
L644:
  %t37 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t37)  ; a Finalize propagated an exception
  unreachable
L643:
  store ptr %t27, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t26)  ; propagates after finalization
  unreachable
L632:
  %t38 = call ptr @__ada_master_current()
  store ptr %t38, ptr %t39
  br label %L645
L647:
  %t40 = load ptr, ptr %t39
  call void @__ada_master_unwind(ptr %t40)
  br label %L646
L645:
  br label %L649
L649:
  %t41 = load i32, ptr %t7
  switch i32 %t41, label %L650 [ i32 1, label %L651 ]
L651:
  store i32 0, ptr %t7
  %t42 = load ptr, ptr %t14
  %t43 = icmp ne ptr %t42, null
  br i1 %t43, label %L652, label %L649
L652:
  store ptr null, ptr %t14
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t42)
          to label %L653 unwind label %L648
L653:
  br label %L649
L648:
  %t44 = landingpad { ptr, i32 }
          cleanup
  br label %L647
L646:
  store i8 1, ptr @__finalize_failed
  br label %L649
L650:
  %t45 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L654, label %L655, !prof !0
L654:
  br label %L644  ; a Finalize propagated an exception
L655:
  store i32 0, ptr %t47
  %t48 = call ptr @__ada_master_current()
  store ptr %t48, ptr %t49
  br label %L656
L658:
  %t50 = load ptr, ptr %t49
  call void @__ada_master_unwind(ptr %t50)
  br label %L657
L656:
  ; [sparrow-open_telemetry.adb:319:7]
  ; ASSIGN Url :=
  ; apply To_Str_Unbound (function)
  %t52 = load {ptr, ptr}, ptr %endpoint_s12859
  %t53 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t52)
          to label %L660 unwind label %L659
L660:
  store ptr %t53, ptr %t54
  store i32 1, ptr %t47
  %t56 = call ptr @__ada_master_current()
  store ptr %t56, ptr %t57
  br label %L661
L663:
  %t58 = load ptr, ptr %t57
  call void @__ada_master_unwind(ptr %t58)
  br label %L662
L661:
  invoke void @sparrow__strings__str_unbound.finalize(ptr @sparrow__open_telemetry__url)
          to label %L665 unwind label %L664
L665:
  call void @llvm.memcpy.p0.p0.i64(ptr @sparrow__open_telemetry__url, ptr %t53, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr @sparrow__open_telemetry__url)
          to label %L666 unwind label %L664
L666:
  br label %L667
L664:
  %t59 = landingpad { ptr, i32 }
          cleanup
  br label %L663
L662:
  store i8 1, ptr @__finalize_failed
  br label %L667
L667:
  %t60 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L668, label %L669, !prof !0
L668:
  %t62 = ptrtoint ptr @__exc.program_error to i64
  %t63 = inttoptr i64 %t62 to ptr
  store ptr %t63, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t64 = load ptr, ptr @__pending_detail
  store ptr %t64, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L658
L669:
  br label %L670
L659:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L658
L657:
  %t66 = call i64 @__ada_current_exception()
  %t67 = load ptr, ptr @__reported_detail
  %t68 = call ptr @__ada_master_current()
  store ptr %t68, ptr %t69
  br label %L671
L673:
  %t70 = load ptr, ptr %t69
  call void @__ada_master_unwind(ptr %t70)
  br label %L672
L671:
  br label %L675
L675:
  %t71 = load i32, ptr %t47
  switch i32 %t71, label %L676 [ i32 1, label %L677 ]
L677:
  store i32 0, ptr %t47
  %t72 = load ptr, ptr %t54
  %t73 = icmp ne ptr %t72, null
  br i1 %t73, label %L678, label %L675
L678:
  store ptr null, ptr %t54
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t72)
          to label %L679 unwind label %L674
L679:
  br label %L675
L674:
  %t74 = landingpad { ptr, i32 }
          cleanup
  br label %L673
L672:
  store i8 1, ptr @__finalize_failed
  br label %L675
L676:
  %t75 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L680, label %L681, !prof !0
L680:
  br label %L644  ; a Finalize propagated an exception
L681:
  store ptr %t67, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t66)  ; propagates after finalization
  unreachable
L670:
  %t77 = call ptr @__ada_master_current()
  store ptr %t77, ptr %t78
  br label %L682
L684:
  %t79 = load ptr, ptr %t78
  call void @__ada_master_unwind(ptr %t79)
  br label %L683
L682:
  br label %L686
L686:
  %t80 = load i32, ptr %t47
  switch i32 %t80, label %L687 [ i32 1, label %L688 ]
L688:
  store i32 0, ptr %t47
  %t81 = load ptr, ptr %t54
  %t82 = icmp ne ptr %t81, null
  br i1 %t82, label %L689, label %L686
L689:
  store ptr null, ptr %t54
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t81)
          to label %L690 unwind label %L685
L690:
  br label %L686
L685:
  %t83 = landingpad { ptr, i32 }
          cleanup
  br label %L684
L683:
  store i8 1, ptr @__finalize_failed
  br label %L686
L687:
  %t84 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L691, label %L692, !prof !0
L691:
  br label %L644  ; a Finalize propagated an exception
L692:
  store i32 0, ptr %t86
  %t87 = call ptr @__ada_master_current()
  store ptr %t87, ptr %t88
  br label %L693
L695:
  %t89 = load ptr, ptr %t88
  call void @__ada_master_unwind(ptr %t89)
  br label %L694
L693:
  ; [sparrow-open_telemetry.adb:320:7]
  ; ASSIGN Header_Lines :=
  ; apply To_Str_Unbound (function)
  %t91 = load {ptr, ptr}, ptr %headers_s12861
  %t92 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t91)
          to label %L697 unwind label %L696
L697:
  store ptr %t92, ptr %t93
  store i32 1, ptr %t86
  %t95 = call ptr @__ada_master_current()
  store ptr %t95, ptr %t96
  br label %L698
L700:
  %t97 = load ptr, ptr %t96
  call void @__ada_master_unwind(ptr %t97)
  br label %L699
L698:
  invoke void @sparrow__strings__str_unbound.finalize(ptr @sparrow__open_telemetry__header_lines)
          to label %L702 unwind label %L701
L702:
  call void @llvm.memcpy.p0.p0.i64(ptr @sparrow__open_telemetry__header_lines, ptr %t92, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr @sparrow__open_telemetry__header_lines)
          to label %L703 unwind label %L701
L703:
  br label %L704
L701:
  %t98 = landingpad { ptr, i32 }
          cleanup
  br label %L700
L699:
  store i8 1, ptr @__finalize_failed
  br label %L704
L704:
  %t99 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t100 = icmp ne i8 %t99, 0
  br i1 %t100, label %L705, label %L706, !prof !0
L705:
  %t101 = ptrtoint ptr @__exc.program_error to i64
  %t102 = inttoptr i64 %t101 to ptr
  store ptr %t102, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t103 = load ptr, ptr @__pending_detail
  store ptr %t103, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L695
L706:
  br label %L707
L696:
  %t104 = landingpad { ptr, i32 }
          cleanup
  br label %L695
L694:
  %t105 = call i64 @__ada_current_exception()
  %t106 = load ptr, ptr @__reported_detail
  %t107 = call ptr @__ada_master_current()
  store ptr %t107, ptr %t108
  br label %L708
L710:
  %t109 = load ptr, ptr %t108
  call void @__ada_master_unwind(ptr %t109)
  br label %L709
L708:
  br label %L712
L712:
  %t110 = load i32, ptr %t86
  switch i32 %t110, label %L713 [ i32 1, label %L714 ]
L714:
  store i32 0, ptr %t86
  %t111 = load ptr, ptr %t93
  %t112 = icmp ne ptr %t111, null
  br i1 %t112, label %L715, label %L712
L715:
  store ptr null, ptr %t93
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t111)
          to label %L716 unwind label %L711
L716:
  br label %L712
L711:
  %t113 = landingpad { ptr, i32 }
          cleanup
  br label %L710
L709:
  store i8 1, ptr @__finalize_failed
  br label %L712
L713:
  %t114 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t115 = icmp ne i8 %t114, 0
  br i1 %t115, label %L717, label %L718, !prof !0
L717:
  br label %L644  ; a Finalize propagated an exception
L718:
  store ptr %t106, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t105)  ; propagates after finalization
  unreachable
L707:
  %t116 = call ptr @__ada_master_current()
  store ptr %t116, ptr %t117
  br label %L719
L721:
  %t118 = load ptr, ptr %t117
  call void @__ada_master_unwind(ptr %t118)
  br label %L720
L719:
  br label %L723
L723:
  %t119 = load i32, ptr %t86
  switch i32 %t119, label %L724 [ i32 1, label %L725 ]
L725:
  store i32 0, ptr %t86
  %t120 = load ptr, ptr %t93
  %t121 = icmp ne ptr %t120, null
  br i1 %t121, label %L726, label %L723
L726:
  store ptr null, ptr %t93
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t120)
          to label %L727 unwind label %L722
L727:
  br label %L723
L722:
  %t122 = landingpad { ptr, i32 }
          cleanup
  br label %L721
L720:
  store i8 1, ptr @__finalize_failed
  br label %L723
L724:
  %t123 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t124 = icmp ne i8 %t123, 0
  br i1 %t124, label %L728, label %L729, !prof !0
L728:
  br label %L644  ; a Finalize propagated an exception
L729:
  ; [sparrow-open_telemetry.adb:321:7]
  ; ASSIGN Batch_Length :=
  %t125 = load i32, ptr %batch_size_s12863
  store i32 %t125, ptr @sparrow__open_telemetry__batch_length  ; assignment
  ; [sparrow-open_telemetry.adb:322:7]
  ; CALL Open
  ; apply Open (procedure)
  %t127 = load i32, ptr %queue_limit_s12862
  %t128 = load i32, ptr %batch_size_s12863
  %t129 = load i1, ptr @sparrow__open_telemetry__queue__open_s3593564459.elab  ; access-before-elaboration flag of Open
  br i1 %t129, label %L731, label %L730, !prof !1
L730:
  br label %L644  ; subprogram body not yet elaborated
L731:
  %t131 = add i32 0, 0  ; static level
  %t132 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t131, ptr %t132 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t133 = call ptr @__ada_master_current()
  store ptr %t133, ptr %t134
  br label %L733
L735:
  %t135 = load ptr, ptr %t134
  call void @__ada_master_unwind(ptr %t135)
  br label %L734
L733:
  invoke void @sparrow__open_telemetry__queue__open_s3593564459(ptr @sparrow__open_telemetry__queue, i32 %t127, i32 %t128)
          to label %L737 unwind label %L736
L737:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L732
L736:
  %t136 = landingpad { ptr, i32 }
          cleanup
  br label %L735
L734:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  call void @__ada_reraise()
  unreachable
L732:
  ; [sparrow-open_telemetry.adb:323:7]
  ; ASSIGN Running :=
  %t138 = call ptr @__ada_collection_allocate (ptr @__ada_pool.sparrow__open_telemetry__sender_access, i64 8)  ; collection bytes
  %t139 = call ptr @__ada_task_start(ptr @task_sparrow__open_telemetry__sender, ptr null, ptr null, ptr @__task_name.1, i64 0, ptr %t138)
  store ptr %t139, ptr %t138  ; store task handle
  store ptr %t138, ptr @sparrow__open_telemetry__running  ; assignment
  ; [sparrow-open_telemetry.adb:324:7]
  ; CALL Set_Exporter
  ; apply Set_Exporter (procedure)
  %t141 = getelementptr i8, ptr @sparrow__open_telemetry__enqueue_s3734746384.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t141, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  %t144 = load double, ptr %sample_ratio_s12860
  call void @sparrow__http__spans__set_exporter_s2775160702({ptr, ptr} %fat, double %t144)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Header_Lines_Of
  ; [sparrow-open_telemetry.adb:327:4]
; ============================================================
define {ptr, ptr} @sparrow__open_telemetry__header_lines_of_s2511072277({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %setting_s12865 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %result_s12866 = alloca [24 x i8], align 8  ; record type
  %first_s12867 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.44 = alloca { ptr, i64, i64 }
  %ss.mark.46 = alloca { ptr, i64, i64 }
  %comma_s12868 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12869 = alloca i32
  %pair__renamed_addr_s12870 = alloca ptr  ; renamed address slot
  %a.bounds.slot.136 = alloca [2 x i32]  ; bounds for 1 dims
  %t141 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %equal_s12872 = alloca i32
  %ss.mark.154 = alloca { ptr, i64, i64 }
  %name_s12934 = alloca {ptr, ptr}
  %a.bounds.slot.193 = alloca [2 x i32]  ; bounds for 1 dims
  %encoded_s12935 = alloca {ptr, ptr}
  %a.bounds.slot.237 = alloca [2 x i32]  ; bounds for 1 dims
  %value_s12936 = alloca {ptr, ptr}
  %a.bounds.slot.297 = alloca [2 x i32]  ; bounds for 1 dims
  %final_s12937 = alloca i32
  %valid_s12938 = alloca i8, align 4
  %t305 = alloca i32  ; copy-in/copy-out temp
  %t308 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.398 = alloca [2 x i32]  ; bounds for 1 dims
  %t514 = alloca ptr
  %t529 = alloca ptr
  %t539 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L739, label %L738, !prof !1  ; stack extent probe
L738:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L739
L739:
  store {ptr, ptr} %p0, ptr %setting_s12865
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L740
L742:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L741
L740:
  ; [sparrow-open_telemetry.adb:328:7]
  ; VAR Result : ptr
  %t9 = getelementptr i8, ptr %result_s12866, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 24, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %result_s12866, i64 0
  %t11 = inttoptr i64 0 to ptr
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Data default
  %t14 = icmp eq ptr %t11, null
  br i1 %t14, label %L745, label %L744
L744:
  %t15 = load {ptr, ptr}, ptr %t11
  br label %L746
L745:
  br label %L746
L746:
  %t13 = phi {ptr, ptr} [ %t15, %L744 ], [ zeroinitializer, %L745 ]
  store {ptr, ptr} %t13, ptr %t12
  %t16 = add i32 0, 0
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L748, label %L747, !prof !1
L747:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; bound check
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L748:
  %t25 = getelementptr i8, ptr %t10, i64 20  ; Last default
  store i32 %t16, ptr %t25
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12866)
          to label %L749 unwind label %L743
L749:
  store i32 1, ptr %t5
  ; [sparrow-open_telemetry.adb:329:7]
  ; VAR First : i32
  %t28 = load {ptr, ptr}, ptr %setting_s12865
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12867
  ; [sparrow-open_telemetry.adb:331:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L750
  ; -- loop header (L750)
L750:
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; -- WHILE condition
  %t35 = load i32, ptr %first_s12867
  %t37 = load {ptr, ptr}, ptr %setting_s12865
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t41 = icmp sle i32 %t35, %a1.last
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L751, label %L752  ; WHILE cond -> body/exit
  ; -- loop body (L751)
L751:
  %ss.mark.entry.45 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.45, ptr %ss.mark.44
  ; [sparrow-open_telemetry.adb:332:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.47 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.47, ptr %ss.mark.46
  ; [sparrow-open_telemetry.adb:333:13]
  ; CONST Comma : i32
  ; apply Index (function)
  ; apply Setting (symbol)
  %t48 = load {ptr, ptr}, ptr %setting_s12865
  %a.data = extractvalue {ptr, ptr} %t48, 0
  %a.bounds.50 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %t55 = load i32, ptr %first_s12867
  %t57 = load {ptr, ptr}, ptr %setting_s12865
  %a.bounds.58 = extractvalue {ptr, ptr} %t57, 1
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = icmp slt i32 %t55, %a1.first.52
  %t62 = icmp sgt i32 %t55, %a1.last.54
  %t63 = or i1 %t61, %t62
  %t64 = icmp slt i32 %a1.last.60, %a1.first.52
  %t65 = or i1 %t63, %t64
  %t66 = icmp sgt i32 %a1.last.60, %a1.last.54
  %t67 = or i1 %t65, %t66
  %t68 = icmp sle i32 %t55, %a1.last.60
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L753, label %L754, !prof !0
L753:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  %t71 = inttoptr i64 %t70 to ptr
  store ptr %t71, ptr @__current_exception  ; slice bound outside array
  %t72 = load ptr, ptr @__pending_detail
  store ptr %t72, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L754:
  %t73 = sub i32 %t55, %a1.first.52
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t73  ; &A (slice'FIRST)
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t55, ptr %a1.first.addr.76
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.60, ptr %a1.last.addr.77
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t80 = getelementptr [1 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.81 = insertvalue {ptr, ptr} undef, ptr %t80, 0
  %fat.82 = insertvalue {ptr, ptr} %fat.data.81, ptr @.bnd44, 1
  %t84 = invoke i32 @sparrow__strings__index_s3792999481({ptr, ptr} %fat, {ptr, ptr} %fat.82, i8 0)
          to label %L755 unwind label %L743
L755:
  store i32 %t84, ptr %comma_s12868
  ; [sparrow-open_telemetry.adb:334:13]
  ; CONST Last : i32
  ; [sparrow-open_telemetry.adb:334:42]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t85 = load i32, ptr %comma_s12868
  %t86 = add i32 0, 0
  %t87 = icmp eq i32 %t85, %t86
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L757, label %L758  ; IF expression condition
L757:
  %t91 = load {ptr, ptr}, ptr %setting_s12865
  %a.bounds.92 = extractvalue {ptr, ptr} %t91, 1
  %a1.last.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.94 = load i32, ptr %a1.last.addr.93
  br label %L759
L759:
  br label %L756
L758:
  %t95 = load i32, ptr %comma_s12868
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L760, label %L761, !prof !0
L760:
  %t101 = ptrtoint ptr @__exc.constraint_error to i64
  %t102 = inttoptr i64 %t101 to ptr
  store ptr %t102, ptr @__current_exception  ; arithmetic overflow
  %t103 = load ptr, ptr @__pending_detail
  store ptr %t103, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L761:
  br label %L762
L762:
  br label %L756
L756:
  %t104 = phi i32 [ %a1.last.94, %L759 ], [ %t99, %L762 ]
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L764, label %L763, !prof !1
L763:
  %t110 = ptrtoint ptr @__exc.constraint_error to i64
  %t111 = inttoptr i64 %t110 to ptr
  store ptr %t111, ptr @__current_exception  ; bound check
  %t112 = load ptr, ptr @__pending_detail
  store ptr %t112, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L764:
  store i32 %t104, ptr %last_s12869
  ; apply Setting (symbol)
  %t113 = load {ptr, ptr}, ptr %setting_s12865
  %a.data.114 = extractvalue {ptr, ptr} %t113, 0
  %a.bounds.115 = extractvalue {ptr, ptr} %t113, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %t120 = load i32, ptr %first_s12867
  %t121 = load i32, ptr %last_s12869
  %t122 = icmp slt i32 %t120, %a1.first.117
  %t123 = icmp sgt i32 %t120, %a1.last.119
  %t124 = or i1 %t122, %t123
  %t125 = icmp slt i32 %t121, %a1.first.117
  %t126 = or i1 %t124, %t125
  %t127 = icmp sgt i32 %t121, %a1.last.119
  %t128 = or i1 %t126, %t127
  %t129 = icmp sle i32 %t120, %t121
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L765, label %L766, !prof !0
L765:
  %t131 = ptrtoint ptr @__exc.constraint_error to i64
  %t132 = inttoptr i64 %t131 to ptr
  store ptr %t132, ptr @__current_exception  ; slice bound outside array
  %t133 = load ptr, ptr @__pending_detail
  store ptr %t133, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L766:
  %t134 = sub i32 %t120, %a1.first.117
  %slice.data.135 = getelementptr inbounds [1 x i8], ptr %a.data.114, i32 %t134  ; &A (slice'FIRST)
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.slot.136, i32 0
  store i32 %t120, ptr %a1.first.addr.137
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.slot.136, i32 1
  store i32 %t121, ptr %a1.last.addr.138
  %fat.data.139 = insertvalue {ptr, ptr} undef, ptr %slice.data.135, 0
  %fat.140 = insertvalue {ptr, ptr} %fat.data.139, ptr %a.bounds.slot.136, 1
  store {ptr, ptr} %fat.140, ptr %t141
  store ptr %t141, ptr %pair__renamed_addr_s12870
  ; [sparrow-open_telemetry.adb:336:13]
  ; CONST Equal : i32
  ; apply Index (function)
  %t142 = load ptr, ptr %pair__renamed_addr_s12870  ; renamed address
  %fat.143 = load {ptr, ptr}, ptr %t142
  %t144 = getelementptr [1 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.145 = insertvalue {ptr, ptr} undef, ptr %t144, 0
  %fat.146 = insertvalue {ptr, ptr} %fat.data.145, ptr @.bnd45, 1
  %t148 = invoke i32 @sparrow__strings__index_s3792999481({ptr, ptr} %fat.143, {ptr, ptr} %fat.146, i8 0)
          to label %L767 unwind label %L743
L767:
  store i32 %t148, ptr %equal_s12872
  ; [sparrow-open_telemetry.adb:338:13]
  ; IF statement
  ; -- evaluate condition
  %t149 = load i32, ptr %equal_s12872
  %t150 = add i32 0, 0
  %t151 = icmp sgt i32 %t149, %t150
  %t152 = zext i1 %t151 to i8
  %t153 = icmp ne i8 %t152, 0
  br i1 %t153, label %L769, label %L770  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L769:
  ; [sparrow-open_telemetry.adb:339:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.155 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.155, ptr %ss.mark.154
  ; [sparrow-open_telemetry.adb:341:19]
  ; CONST Name : {ptr, ptr}
  ; apply Trim (function)
  ; apply Pair (symbol)
  %t156 = load ptr, ptr %pair__renamed_addr_s12870  ; renamed address
  %fat.157 = load {ptr, ptr}, ptr %t156
  %a.data.158 = extractvalue {ptr, ptr} %fat.157, 0
  %a.bounds.159 = extractvalue {ptr, ptr} %fat.157, 1
  %a1.first.addr.160 = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  %a1.first.161 = load i32, ptr %a1.first.addr.160
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.159, i32 1
  %a1.last.163 = load i32, ptr %a1.last.addr.162
  %t165 = load ptr, ptr %pair__renamed_addr_s12870  ; renamed address
  %fat.166 = load {ptr, ptr}, ptr %t165
  %a.bounds.167 = extractvalue {ptr, ptr} %fat.166, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %t170 = load i32, ptr %equal_s12872
  %t171 = add i32 0, 1
  %t173 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t170, i32 %t171)
  %t174 = extractvalue {i32, i1} %t173, 0
  %t175 = extractvalue {i32, i1} %t173, 1
  br i1 %t175, label %L771, label %L772, !prof !0
L771:
  %t176 = ptrtoint ptr @__exc.constraint_error to i64
  %t177 = inttoptr i64 %t176 to ptr
  store ptr %t177, ptr @__current_exception  ; arithmetic overflow
  %t178 = load ptr, ptr @__pending_detail
  store ptr %t178, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L772:
  %t179 = icmp slt i32 %a1.first.169, %a1.first.161
  %t180 = icmp sgt i32 %a1.first.169, %a1.last.163
  %t181 = or i1 %t179, %t180
  %t182 = icmp slt i32 %t174, %a1.first.161
  %t183 = or i1 %t181, %t182
  %t184 = icmp sgt i32 %t174, %a1.last.163
  %t185 = or i1 %t183, %t184
  %t186 = icmp sle i32 %a1.first.169, %t174
  %t187 = and i1 %t185, %t186
  br i1 %t187, label %L773, label %L774, !prof !0
L773:
  %t188 = ptrtoint ptr @__exc.constraint_error to i64
  %t189 = inttoptr i64 %t188 to ptr
  store ptr %t189, ptr @__current_exception  ; slice bound outside array
  %t190 = load ptr, ptr @__pending_detail
  store ptr %t190, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L774:
  %t191 = sub i32 %a1.first.169, %a1.first.161
  %slice.data.192 = getelementptr inbounds [1 x i8], ptr %a.data.158, i32 %t191  ; &A (slice'FIRST)
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.slot.193, i32 0
  store i32 %a1.first.169, ptr %a1.first.addr.194
  %a1.last.addr.195 = getelementptr inbounds i32, ptr %a.bounds.slot.193, i32 1
  store i32 %t174, ptr %a1.last.addr.195
  %fat.data.196 = insertvalue {ptr, ptr} undef, ptr %slice.data.192, 0
  %fat.197 = insertvalue {ptr, ptr} %fat.data.196, ptr %a.bounds.slot.193, 1
  %t199 = invoke {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %fat.197, i8 2)
          to label %L775 unwind label %L743
L775:
  store {ptr, ptr} %t199, ptr %name_s12934  ; the object IS the result
  ; [sparrow-open_telemetry.adb:342:19]
  ; CONST Encoded : {ptr, ptr}
  ; apply Trim (function)
  ; apply Pair (symbol)
  %t200 = load ptr, ptr %pair__renamed_addr_s12870  ; renamed address
  %fat.201 = load {ptr, ptr}, ptr %t200
  %a.data.202 = extractvalue {ptr, ptr} %fat.201, 0
  %a.bounds.203 = extractvalue {ptr, ptr} %fat.201, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.203, i32 1
  %a1.last.207 = load i32, ptr %a1.last.addr.206
  %t208 = load i32, ptr %equal_s12872
  %t209 = add i32 0, 1
  %t211 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t208, i32 %t209)
  %t212 = extractvalue {i32, i1} %t211, 0
  %t213 = extractvalue {i32, i1} %t211, 1
  br i1 %t213, label %L776, label %L777, !prof !0
L776:
  %t214 = ptrtoint ptr @__exc.constraint_error to i64
  %t215 = inttoptr i64 %t214 to ptr
  store ptr %t215, ptr @__current_exception  ; arithmetic overflow
  %t216 = load ptr, ptr @__pending_detail
  store ptr %t216, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L777:
  %t218 = load ptr, ptr %pair__renamed_addr_s12870  ; renamed address
  %fat.219 = load {ptr, ptr}, ptr %t218
  %a.bounds.220 = extractvalue {ptr, ptr} %fat.219, 1
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %t223 = icmp slt i32 %t212, %a1.first.205
  %t224 = icmp sgt i32 %t212, %a1.last.207
  %t225 = or i1 %t223, %t224
  %t226 = icmp slt i32 %a1.last.222, %a1.first.205
  %t227 = or i1 %t225, %t226
  %t228 = icmp sgt i32 %a1.last.222, %a1.last.207
  %t229 = or i1 %t227, %t228
  %t230 = icmp sle i32 %t212, %a1.last.222
  %t231 = and i1 %t229, %t230
  br i1 %t231, label %L778, label %L779, !prof !0
L778:
  %t232 = ptrtoint ptr @__exc.constraint_error to i64
  %t233 = inttoptr i64 %t232 to ptr
  store ptr %t233, ptr @__current_exception  ; slice bound outside array
  %t234 = load ptr, ptr @__pending_detail
  store ptr %t234, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L779:
  %t235 = sub i32 %t212, %a1.first.205
  %slice.data.236 = getelementptr inbounds [1 x i8], ptr %a.data.202, i32 %t235  ; &A (slice'FIRST)
  %a1.first.addr.238 = getelementptr inbounds i32, ptr %a.bounds.slot.237, i32 0
  store i32 %t212, ptr %a1.first.addr.238
  %a1.last.addr.239 = getelementptr inbounds i32, ptr %a.bounds.slot.237, i32 1
  store i32 %a1.last.222, ptr %a1.last.addr.239
  %fat.data.240 = insertvalue {ptr, ptr} undef, ptr %slice.data.236, 0
  %fat.241 = insertvalue {ptr, ptr} %fat.data.240, ptr %a.bounds.slot.237, 1
  %t243 = invoke {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %fat.241, i8 2)
          to label %L780 unwind label %L743
L780:
  store {ptr, ptr} %t243, ptr %encoded_s12935  ; the object IS the result
  ; [sparrow-open_telemetry.adb:343:19]
  ; VAR Value : {ptr, ptr}
  %t245 = load {ptr, ptr}, ptr %encoded_s12935
  %a.bounds.246 = extractvalue {ptr, ptr} %t245, 1
  %a1.first.addr.247 = getelementptr inbounds i32, ptr %a.bounds.246, i32 0
  %a1.first.248 = load i32, ptr %a1.first.addr.247
  %a1.last.addr.249 = getelementptr inbounds i32, ptr %a.bounds.246, i32 1
  %a1.last.250 = load i32, ptr %a1.last.addr.249
  %t251 = sext i32 %a1.first.248 to i64
  %t252 = sext i32 %a1.last.250 to i64
  %t253 = sub i64 %t252, %t251
  %t254 = add i64 %t253, 1
  %t255 = icmp sgt i64 %t251, %t252
  %t256 = select i1 %t255, i64 0, i64 %t254
  %t257 = add i32 0, 1
  %t259 = sext i32 %t257 to i64
  %t260 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t256, i64 %t259)
  %t261 = extractvalue {i64, i1} %t260, 0
  %t262 = extractvalue {i64, i1} %t260, 1
  br i1 %t262, label %L781, label %L782, !prof !0
L781:
  %t263 = ptrtoint ptr @__exc.constraint_error to i64
  %t264 = inttoptr i64 %t263 to ptr
  store ptr %t264, ptr @__current_exception  ; arithmetic overflow
  %t265 = load ptr, ptr @__pending_detail
  store ptr %t265, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L782:
  %t267 = trunc i64 %t261 to i32
  %t270 = icmp slt i32 1, 1
  %t271 = icmp sgt i32 %t267, 2147483647
  %t272 = or i1 %t270, %t271
  %t273 = icmp sle i32 1, %t267
  %t274 = and i1 %t272, %t273
  br i1 %t274, label %L783, label %L784, !prof !0
L783:
  %t275 = ptrtoint ptr @__exc.constraint_error to i64
  %t276 = inttoptr i64 %t275 to ptr
  store ptr %t276, ptr @__current_exception  ; index range not compatible with index subtype
  %t277 = load ptr, ptr @__pending_detail
  store ptr %t277, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L784:
  %t279 = trunc i64 %t261 to i32
  %t280 = sext i32 1 to i64
  %t281 = sext i32 %t279 to i64
  %t282 = sub i64 %t281, %t280
  %t283 = add i64 %t282, 1
  %t284 = icmp sgt i64 %t280, %t281
  %t285 = select i1 %t284, i64 0, i64 %t283
  %t286 = mul i64 %t285, 1
  %t287 = icmp ugt i64 %t286, 2147483647
  br i1 %t287, label %L785, label %L786, !prof !0
L785:
  %t288 = ptrtoint ptr @__exc.storage_error to i64
  %t289 = inttoptr i64 %t288 to ptr
  store ptr %t289, ptr @__current_exception  ; array object size exceeds INTEGER range
  %t290 = load ptr, ptr @__pending_detail
  store ptr %t290, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L786:
  %stack.now.291 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.292 = ptrtoint ptr %stack.now.291 to i64
  %frame.reaches = sub i64 %stack.now.addr.292, %t286  ; where this frame reaches
  %stack.floor.294 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.295 = icmp ugt i64 %frame.reaches, %stack.floor.294
  br i1 %stack.fits.295, label %L788, label %L787, !prof !1  ; stack extent probe
L787:
  invoke void @__ada_stack_check(i64 %t286)  ; storage exhaustion check
          to label %L789 unwind label %L743
L789:
  br label %L788
L788:
  %t296 = alloca i8, i64 %t286, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t296)
  %a1.first.addr.298 = getelementptr inbounds i32, ptr %a.bounds.slot.297, i32 0
  store i32 1, ptr %a1.first.addr.298
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.slot.297, i32 1
  store i32 %t279, ptr %a1.last.addr.299
  %fat.data.300 = insertvalue {ptr, ptr} undef, ptr %t296, 0
  %fat.301 = insertvalue {ptr, ptr} %fat.data.300, ptr %a.bounds.slot.297, 1
  store {ptr, ptr} %fat.301, ptr %value_s12936
  ; [sparrow-open_telemetry.adb:344:19]
  ; VAR Final : i32
  ; [sparrow-open_telemetry.adb:345:19]
  ; VAR Valid : i8
  ; [sparrow-open_telemetry.adb:347:19]
  ; CALL Percent_Decode
  ; apply Percent_Decode (procedure)
  %t302 = load {ptr, ptr}, ptr %encoded_s12935
  %t306 = load i32, ptr %final_s12937
  store i32 %t306, ptr %t305  ; copy-in
  %t309 = load i8, ptr %valid_s12938
  store i8 %t309, ptr %t308  ; copy-in
  invoke void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr} %t302, ptr %value_s12936, ptr %t305, ptr %t308, i8 0)
          to label %L790 unwind label %L743
L790:
  %t311 = load i32, ptr %t305  ; copy-out
  %t314 = icmp sge i32 %t311, 0
  %t315 = icmp sle i32 %t311, 2147483647
  %t316 = and i1 %t314, %t315
  br i1 %t316, label %L792, label %L791, !prof !1
L791:
  %t317 = ptrtoint ptr @__exc.constraint_error to i64
  %t318 = inttoptr i64 %t317 to ptr
  store ptr %t318, ptr @__current_exception  ; bound check
  %t319 = load ptr, ptr @__pending_detail
  store ptr %t319, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L792:
  store i32 %t311, ptr %final_s12937  ; OUT param copy-back
  %t320 = load i8, ptr %t308  ; copy-out
  %t323 = sext i8 %t320 to i32
  %t324 = icmp sge i32 %t323, 0
  %t325 = icmp sle i32 %t323, 1
  %t326 = and i1 %t324, %t325
  br i1 %t326, label %L794, label %L793, !prof !1
L793:
  %t327 = ptrtoint ptr @__exc.constraint_error to i64
  %t328 = inttoptr i64 %t327 to ptr
  store ptr %t328, ptr @__current_exception  ; bound check
  %t329 = load ptr, ptr @__pending_detail
  store ptr %t329, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L794:
  store i8 %t320, ptr %valid_s12938  ; OUT param copy-back
  ; [sparrow-open_telemetry.adb:348:19]
  ; IF statement
  ; -- evaluate condition
  %t330 = load i8, ptr %valid_s12938
  %t331 = icmp ne i8 %t330, 0
  br label %Landthen_check798
Landthen_check798:
  br i1 %t331, label %Landthen_right796, label %Landthen_done797
Landthen_right796:
  %t333 = load {ptr, ptr}, ptr %name_s12934
  %a.bounds.334 = extractvalue {ptr, ptr} %t333, 1
  %a1.first.addr.335 = getelementptr inbounds i32, ptr %a.bounds.334, i32 0
  %a1.first.336 = load i32, ptr %a1.first.addr.335
  %a1.last.addr.337 = getelementptr inbounds i32, ptr %a.bounds.334, i32 1
  %a1.last.338 = load i32, ptr %a1.last.addr.337
  %t339 = sext i32 %a1.first.336 to i64
  %t340 = sext i32 %a1.last.338 to i64
  %t341 = sub i64 %t340, %t339
  %t342 = add i64 %t341, 1
  %t343 = icmp sgt i64 %t339, %t340
  %t344 = select i1 %t343, i64 0, i64 %t342
  %t345 = add i32 0, 0
  %t347 = sext i32 %t345 to i64
  %t346 = icmp sgt i64 %t344, %t347
  %t348 = zext i1 %t346 to i8
  %t349 = icmp ne i8 %t348, 0
  br label %Landthen_merge799
Landthen_merge799:
  br label %Landthen_done797
Landthen_done797:
  %t350 = phi i1 [ false, %Landthen_check798 ], [ %t349, %Landthen_merge799 ]
  %t351 = zext i1 %t350 to i8
  %t352 = icmp ne i8 %t351, 0
  br i1 %t352, label %L800, label %L801  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L800:
  ; [sparrow-open_telemetry.adb:349:22]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t354 = invoke i32 @sparrow__strings__length_s4131204560(ptr %result_s12866)
          to label %L803 unwind label %L743
L803:
  %t355 = add i32 0, 0
  %t356 = icmp sgt i32 %t354, %t355
  %t357 = zext i1 %t356 to i8
  %t358 = icmp ne i8 %t357, 0
  br i1 %t358, label %L804, label %L805  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L804:
  ; [sparrow-open_telemetry.adb:350:25]
  ; CALL Append
  ; apply Append (procedure)
  %t363 = zext i8 10 to i32
  %t364 = icmp sge i32 %t363, 0
  %t365 = icmp sle i32 %t363, 255
  %t366 = and i1 %t364, %t365
  br i1 %t366, label %L807, label %L806, !prof !1
L806:
  %t367 = ptrtoint ptr @__exc.constraint_error to i64
  %t368 = inttoptr i64 %t367 to ptr
  store ptr %t368, ptr @__current_exception  ; bound check
  %t369 = load ptr, ptr @__pending_detail
  store ptr %t369, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L807:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12866, i8 10)
          to label %L808 unwind label %L743
L808:
  br label %L802
L805:
  br label %L802
  ; -- END IF
L802:
  ; [sparrow-open_telemetry.adb:352:22]
  ; CALL Append
  ; apply Append (procedure)
  %t371 = load {ptr, ptr}, ptr %name_s12934
  %t372 = getelementptr [2 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.373 = insertvalue {ptr, ptr} undef, ptr %t372, 0
  %fat.374 = insertvalue {ptr, ptr} %fat.data.373, ptr @.bnd46, 1
  ; apply Value (symbol)
  %t375 = load {ptr, ptr}, ptr %value_s12936
  %a.data.376 = extractvalue {ptr, ptr} %t375, 0
  %a.bounds.377 = extractvalue {ptr, ptr} %t375, 1
  %a1.first.addr.378 = getelementptr inbounds i32, ptr %a.bounds.377, i32 0
  %a1.first.379 = load i32, ptr %a1.first.addr.378
  %a1.last.addr.380 = getelementptr inbounds i32, ptr %a.bounds.377, i32 1
  %a1.last.381 = load i32, ptr %a1.last.addr.380
  %t382 = add i32 0, 1
  %t383 = load i32, ptr %final_s12937
  %t384 = icmp slt i32 %t382, %a1.first.379
  %t385 = icmp sgt i32 %t382, %a1.last.381
  %t386 = or i1 %t384, %t385
  %t387 = icmp slt i32 %t383, %a1.first.379
  %t388 = or i1 %t386, %t387
  %t389 = icmp sgt i32 %t383, %a1.last.381
  %t390 = or i1 %t388, %t389
  %t391 = icmp sle i32 %t382, %t383
  %t392 = and i1 %t390, %t391
  br i1 %t392, label %L809, label %L810, !prof !0
L809:
  %t393 = ptrtoint ptr @__exc.constraint_error to i64
  %t394 = inttoptr i64 %t393 to ptr
  store ptr %t394, ptr @__current_exception  ; slice bound outside array
  %t395 = load ptr, ptr @__pending_detail
  store ptr %t395, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L810:
  %t396 = sub i32 %t382, %a1.first.379
  %slice.data.397 = getelementptr inbounds [1 x i8], ptr %a.data.376, i32 %t396  ; &A (slice'FIRST)
  %a1.first.addr.399 = getelementptr inbounds i32, ptr %a.bounds.slot.398, i32 0
  store i32 %t382, ptr %a1.first.addr.399
  %a1.last.addr.400 = getelementptr inbounds i32, ptr %a.bounds.slot.398, i32 1
  store i32 %t383, ptr %a1.last.addr.400
  %fat.data.401 = insertvalue {ptr, ptr} undef, ptr %slice.data.397, 0
  %fat.402 = insertvalue {ptr, ptr} %fat.data.401, ptr %a.bounds.slot.398, 1
  %a.bounds.403 = extractvalue {ptr, ptr} %t371, 1
  %a1.first.addr.404 = getelementptr inbounds i32, ptr %a.bounds.403, i32 0
  %a1.first.405 = load i32, ptr %a1.first.addr.404
  %a1.last.addr.406 = getelementptr inbounds i32, ptr %a.bounds.403, i32 1
  %a1.last.407 = load i32, ptr %a1.last.addr.406
  %a.data.408 = extractvalue {ptr, ptr} %t371, 0
  %a.bounds.409 = extractvalue {ptr, ptr} %fat.374, 1
  %a1.first.addr.410 = getelementptr inbounds i32, ptr %a.bounds.409, i32 0
  %a1.first.411 = load i32, ptr %a1.first.addr.410
  %a1.last.addr.412 = getelementptr inbounds i32, ptr %a.bounds.409, i32 1
  %a1.last.413 = load i32, ptr %a1.last.addr.412
  %a.data.414 = extractvalue {ptr, ptr} %fat.374, 0
  %a.bounds.415 = extractvalue {ptr, ptr} %fat.402, 1
  %a1.first.addr.416 = getelementptr inbounds i32, ptr %a.bounds.415, i32 0
  %a1.first.417 = load i32, ptr %a1.first.addr.416
  %a1.last.addr.418 = getelementptr inbounds i32, ptr %a.bounds.415, i32 1
  %a1.last.419 = load i32, ptr %a1.last.addr.418
  %a.data.420 = extractvalue {ptr, ptr} %fat.402, 0
  %t421 = sext i32 %a1.first.405 to i64
  %t422 = sext i32 %a1.last.407 to i64
  %t423 = sub i64 %t422, %t421
  %t424 = add i64 %t423, 1
  %t425 = icmp sgt i64 %t421, %t422
  %t426 = select i1 %t425, i64 0, i64 %t424
  %t427 = sext i32 %a1.first.411 to i64
  %t428 = sext i32 %a1.last.413 to i64
  %t429 = sub i64 %t428, %t427
  %t430 = add i64 %t429, 1
  %t431 = icmp sgt i64 %t427, %t428
  %t432 = select i1 %t431, i64 0, i64 %t430
  %t433 = add i64 %t426, %t432
  %t434 = sext i32 %a1.first.417 to i64
  %t435 = sext i32 %a1.last.419 to i64
  %t436 = sub i64 %t435, %t434
  %t437 = add i64 %t436, 1
  %t438 = icmp sgt i64 %t434, %t435
  %t439 = select i1 %t438, i64 0, i64 %t437
  %t440 = add i64 %t433, %t439
  %t441 = icmp eq i64 %t426, 0
  %t442 = select i1 %t441, i32 %a1.first.411, i32 %a1.first.405  ; result low (null-left → right's low)
  %t443 = icmp eq i64 %t433, 0
  %t444 = select i1 %t443, i32 %a1.first.417, i32 %t442  ; result low (null-left → right's low)
  %t445 = sext i32 %t444 to i64
  %t446 = add i64 %t445, %t440
  %t447 = sub i64 %t446, 1  ; low + total_len - 1
  %t448 = sext i32 %a1.last.419 to i64
  %t449 = select i1 %t443, i64 %t448, i64 %t447  ; result high (null-left → right's high)
  %t450 = icmp ne i64 %t440, 0
  %t452 = sext i32 2147483647 to i64
  %t453 = icmp sgt i64 %t449, %t452
  %t454 = and i1 %t453, %t450  ; upper-bound check (non-null result)
  br i1 %t454, label %L811, label %L812, !prof !0
L811:
  %t455 = ptrtoint ptr @__exc.constraint_error to i64
  %t456 = inttoptr i64 %t455 to ptr
  store ptr %t456, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t457 = load ptr, ptr @__pending_detail
  store ptr %t457, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L812:
  %a.block.bytes = add i64 %t440, 8  ; bounds and elements together
  %a.bounds.459 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L813 unwind label %L743
L813:
  %a.data.460 = getelementptr i8, ptr %a.bounds.459, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.460, ptr %a.data.408, i64 %t426, i1 false)
  %t461 = getelementptr i8, ptr %a.data.460, i64 %t426
  call void @llvm.memcpy.p0.p0.i64(ptr %t461, ptr %a.data.414, i64 %t432, i1 false)
  %t462 = add i64 %t426, %t432  ; past operand 2
  %t463 = getelementptr i8, ptr %a.data.460, i64 %t462
  call void @llvm.memcpy.p0.p0.i64(ptr %t463, ptr %a.data.420, i64 %t439, i1 false)
  %t464 = trunc i64 %t449 to i32
  %a1.first.addr.465 = getelementptr inbounds i32, ptr %a.bounds.459, i32 0
  store i32 %t444, ptr %a1.first.addr.465
  %a1.last.addr.466 = getelementptr inbounds i32, ptr %a.bounds.459, i32 1
  store i32 %t464, ptr %a1.last.addr.466
  %fat.data.467 = insertvalue {ptr, ptr} undef, ptr %a.data.460, 0
  %fat.468 = insertvalue {ptr, ptr} %fat.data.467, ptr %a.bounds.459, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12866, {ptr, ptr} %fat.468)
          to label %L814 unwind label %L743
L814:
  br label %L795
L801:
  br label %L795
  ; -- END IF
L795:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.154
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L768
L770:
  br label %L768
  ; -- END IF
L768:
  ; [sparrow-open_telemetry.adb:356:13]
  ; ASSIGN First :=
  %t470 = load i32, ptr %last_s12869
  %t471 = add i32 0, 2
  %t473 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t470, i32 %t471)
  %t474 = extractvalue {i32, i1} %t473, 0
  %t475 = extractvalue {i32, i1} %t473, 1
  br i1 %t475, label %L815, label %L816, !prof !0
L815:
  %t476 = ptrtoint ptr @__exc.constraint_error to i64
  %t477 = inttoptr i64 %t476 to ptr
  store ptr %t477, ptr @__current_exception  ; arithmetic overflow
  %t478 = load ptr, ptr @__pending_detail
  store ptr %t478, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L816:
  %t482 = icmp sge i32 %t474, 1
  %t483 = icmp sle i32 %t474, 2147483647
  %t484 = and i1 %t482, %t483
  br i1 %t484, label %L818, label %L817, !prof !1
L817:
  %t485 = ptrtoint ptr @__exc.constraint_error to i64
  %t486 = inttoptr i64 %t485 to ptr
  store ptr %t486, ptr @__current_exception  ; bound check
  %t487 = load ptr, ptr @__pending_detail
  store ptr %t487, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L818:
  store i32 %t474, ptr %first_s12867  ; assignment
  %ss.mark.held.488 = load { ptr, i64, i64 }, ptr %ss.mark.46
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.488)  ; secondary stack master left
  %ss.mark.held.489 = load { ptr, i64, i64 }, ptr %ss.mark.44
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.489)  ; secondary stack master left
  %ss.mark.held.490 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.490)  ; secondary stack reclaimed
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L750
  ; -- END LOOP (L752)
L752:
  %ss.mark.held.491 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.491)  ; secondary stack master left
  ; [sparrow-open_telemetry.adb:359:7]
  ; RETURN from Header_Lines_Of
  ; apply To_Str (function)
  %t493 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12866)
          to label %L819 unwind label %L743
L819:
  %a.data.494 = extractvalue {ptr, ptr} %t493, 0
  %a.bounds.495 = extractvalue {ptr, ptr} %t493, 1
  %a1.first.addr.496 = getelementptr inbounds i32, ptr %a.bounds.495, i32 0
  %a1.first.497 = load i32, ptr %a1.first.addr.496
  %a1.last.addr.498 = getelementptr inbounds i32, ptr %a.bounds.495, i32 1
  %a1.last.499 = load i32, ptr %a1.last.addr.498
  %t500 = sext i32 %a1.first.497 to i64
  %t501 = sext i32 %a1.last.499 to i64
  %t502 = sub i64 %t501, %t500
  %t503 = add i64 %t502, 1
  %t504 = icmp sgt i64 %t500, %t501
  %t505 = select i1 %t504, i64 0, i64 %t503
  %t506 = mul i64 %t505, 1
  %a.block.bytes.507 = add i64 %t506, 8  ; bounds and elements together
  %a.bounds.508 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.507)
          to label %L820 unwind label %L743
L820:
  %a.data.509 = getelementptr i8, ptr %a.bounds.508, i64 8
  %a.bounds.510 = extractvalue {ptr, ptr} %t493, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.508, ptr %a.bounds.510, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.509, ptr %a.data.494, i64 %t506, i1 false)
  %fat.data.511 = insertvalue {ptr, ptr} undef, ptr %a.data.509, 0
  %fat.512 = insertvalue {ptr, ptr} %fat.data.511, ptr %a.bounds.508, 1
  %t513 = call ptr @__ada_master_current()
  store ptr %t513, ptr %t514
  br label %L821
L823:
  %t515 = load ptr, ptr %t514
  call void @__ada_master_unwind(ptr %t515)
  br label %L822
L821:
  br label %L825
L825:
  %t516 = load i32, ptr %t5
  switch i32 %t516, label %L826 [ i32 1, label %L827 ]
L827:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12866)
          to label %L828 unwind label %L824
L828:
  br label %L825
L824:
  %t519 = landingpad { ptr, i32 }
          cleanup
  br label %L823
L822:
  store i8 1, ptr @__finalize_failed
  br label %L825
L826:
  %t520 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t521 = icmp ne i8 %t520, 0
  br i1 %t521, label %L829, label %L830, !prof !0
L829:
  %t522 = ptrtoint ptr @__exc.program_error to i64
  %t523 = inttoptr i64 %t522 to ptr
  store ptr %t523, ptr @__current_exception  ; a Finalize propagated an exception
  %t524 = load ptr, ptr @__pending_detail
  store ptr %t524, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L742
L830:
  ret {ptr, ptr} %fat.512
L743:
  %t525 = landingpad { ptr, i32 }
          cleanup
  br label %L742
L741:
  %t526 = call i64 @__ada_current_exception()
  %t527 = load ptr, ptr @__reported_detail
  %t528 = call ptr @__ada_master_current()
  store ptr %t528, ptr %t529
  br label %L832
L834:
  %t530 = load ptr, ptr %t529
  call void @__ada_master_unwind(ptr %t530)
  br label %L833
L832:
  br label %L836
L836:
  %t531 = load i32, ptr %t5
  switch i32 %t531, label %L837 [ i32 1, label %L838 ]
L838:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12866)
          to label %L839 unwind label %L835
L839:
  br label %L836
L835:
  %t534 = landingpad { ptr, i32 }
          cleanup
  br label %L834
L833:
  store i8 1, ptr @__finalize_failed
  br label %L836
L837:
  %t535 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t536 = icmp ne i8 %t535, 0
  br i1 %t536, label %L840, label %L841, !prof !0
L840:
  br label %L842
L842:
  %t537 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t537)  ; a Finalize propagated an exception
  unreachable
L841:
  store ptr %t527, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t526)  ; propagates after finalization
  unreachable
L831:
  %t538 = call ptr @__ada_master_current()
  store ptr %t538, ptr %t539
  br label %L843
L845:
  %t540 = load ptr, ptr %t539
  call void @__ada_master_unwind(ptr %t540)
  br label %L844
L843:
  br label %L847
L847:
  %t541 = load i32, ptr %t5
  switch i32 %t541, label %L848 [ i32 1, label %L849 ]
L849:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12866)
          to label %L850 unwind label %L846
L850:
  br label %L847
L846:
  %t544 = landingpad { ptr, i32 }
          cleanup
  br label %L845
L844:
  store i8 1, ptr @__finalize_failed
  br label %L847
L848:
  %t545 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t546 = icmp ne i8 %t545, 0
  br i1 %t546, label %L851, label %L852, !prof !0
L851:
  br label %L842  ; a Finalize propagated an exception
L852:
  br label %L842  ; missing return
}


; ============================================================
; PROCEDURE Start_From_Environment
  ; [sparrow-open_telemetry.adb:362:4]
; ============================================================
define void @sparrow__open_telemetry__start_from_environment_s3462114318({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %default_service_s12939 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %traces_endpoint_s12941 = alloca {ptr, ptr}
  %base_endpoint_s12942 = alloca {ptr, ptr}
  %service_s12943 = alloca {ptr, ptr}
  %ratio_text_s12944 = alloca {ptr, ptr}
  %ratio_s12945 = alloca double
  %ss.mark.87 = alloca { ptr, i64, i64 }
  %t90 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L854, label %L853, !prof !1  ; stack extent probe
L853:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L854
L854:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %default_service_s12939
  %started_s12940 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-open_telemetry.adb:363:7]
  ; CONST Traces_Endpoint : {ptr, ptr}
  ; apply Environment (function)
  %t7 = getelementptr [34 x i8], ptr @.str46, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd47, 1
  %t10 = call {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %fat)
  store {ptr, ptr} %t10, ptr %traces_endpoint_s12941  ; the object IS the result
  ; [sparrow-open_telemetry.adb:364:7]
  ; CONST Base_Endpoint : {ptr, ptr}
  ; apply Environment (function)
  %t11 = getelementptr [27 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd48, 1
  %t14 = call {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %fat.13)
  store {ptr, ptr} %t14, ptr %base_endpoint_s12942  ; the object IS the result
  ; [sparrow-open_telemetry.adb:365:7]
  ; CONST Service : {ptr, ptr}
  ; apply Environment (function)
  %t15 = getelementptr [17 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd49, 1
  %t18 = call {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %fat.17)
  store {ptr, ptr} %t18, ptr %service_s12943  ; the object IS the result
  ; [sparrow-open_telemetry.adb:366:7]
  ; CONST Ratio_Text : {ptr, ptr}
  ; apply Environment (function)
  %t19 = getelementptr [23 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd50, 1
  %t22 = call {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %fat.21)
  store {ptr, ptr} %t22, ptr %ratio_text_s12944  ; the object IS the result
  ; [sparrow-open_telemetry.adb:367:7]
  ; VAR Ratio : double
  store double 0x3FF0000000000000, ptr %ratio_s12945
  store i1 true, ptr @without_slash_s12946.elab  ; Without_Slash body elaborated
  ; [sparrow-open_telemetry.adb:372:7]
  ; ASSIGN Started :=
  %t25 = load {ptr, ptr}, ptr %traces_endpoint_s12941
  %a.bounds = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t31 = sext i32 %a1.first to i64
  %t32 = sext i32 %a1.last to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = add i32 0, 0
  %t39 = sext i32 %t37 to i64
  %t38 = icmp sgt i64 %t36, %t39
  %t40 = zext i1 %t38 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Lorelse_check857
Lorelse_check857:
  br i1 %t41, label %Lorelse_done856, label %Lorelse_right855
Lorelse_right855:
  %t43 = load {ptr, ptr}, ptr %base_endpoint_s12942
  %a.bounds.44 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %t49 = sext i32 %a1.first.46 to i64
  %t50 = sext i32 %a1.last.48 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = add i32 0, 0
  %t57 = sext i32 %t55 to i64
  %t56 = icmp sgt i64 %t54, %t57
  %t58 = zext i1 %t56 to i8
  %t59 = icmp ne i8 %t58, 0
  br label %Lorelse_merge858
Lorelse_merge858:
  br label %Lorelse_done856
Lorelse_done856:
  %t60 = phi i1 [ true, %Lorelse_check857 ], [ %t59, %Lorelse_merge858 ]
  %t61 = zext i1 %t60 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t61, ptr %started_s12940  ; assignment
  ; [sparrow-open_telemetry.adb:373:7]
  ; IF statement
  ; -- evaluate condition
  %t63 = load i8, ptr %started_s12940
  %t65 = icmp ne i8 %t63, 0
  %t66 = xor i1 %t65, 1
  %t64 = zext i1 %t66 to i8
  %t67 = icmp ne i8 %t64, 0
  br i1 %t67, label %L860, label %L861  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L860:
  ; [sparrow-open_telemetry.adb:374:10]
  ; RETURN from Start_From_Environment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L861:
  br label %L859
  ; -- END IF
L859:
  ; [sparrow-open_telemetry.adb:376:7]
  ; IF statement
  ; -- evaluate condition
  %t70 = load {ptr, ptr}, ptr %ratio_text_s12944
  %a.bounds.71 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %t76 = sext i32 %a1.first.73 to i64
  %t77 = sext i32 %a1.last.75 to i64
  %t78 = sub i64 %t77, %t76
  %t79 = add i64 %t78, 1
  %t80 = icmp sgt i64 %t76, %t77
  %t81 = select i1 %t80, i64 0, i64 %t79
  %t82 = add i32 0, 0
  %t84 = sext i32 %t82 to i64
  %t83 = icmp sgt i64 %t81, %t84
  %t85 = zext i1 %t83 to i8
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L863, label %L864  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L863:
  ; [sparrow-open_telemetry.adb:377:10]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.88 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.88, ptr %ss.mark.87
  ; -- setup exception handler for statement part
  %t89 = call ptr @__ada_master_current()
  store ptr %t89, ptr %t90
  br label %L866
L868:
  %t91 = load ptr, ptr %t90
  call void @__ada_master_unwind(ptr %t91)
  br label %L867
L866:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-open_telemetry.adb:378:13]
  ; ASSIGN Ratio :=
  ; apply To_String (function)
  %t97 = load {ptr, ptr}, ptr %ratio_text_s12944
  %t98 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t97)
          to label %L870 unwind label %L869
L870:
  %t99 = invoke double @__ada_float_value({ptr, ptr} %t98)
          to label %L871 unwind label %L869
L871:
  %t100 = fcmp olt double 0x3FF0000000000000, %t99
  %t94 = select i1 %t100, double 0x3FF0000000000000, double %t99  ; 'MIN
  %t101 = fcmp ogt double 0x0000000000000000, %t94
  %t92 = select i1 %t101, double 0x0000000000000000, double %t94  ; 'MAX
  store double %t92, ptr %ratio_s12945  ; assignment
  ; -- normal exit: leave the protected frame
  br label %L865
L869:
  %t103 = landingpad { ptr, i32 }
          cleanup
  br label %L868
L867:
  ; -- EXCEPTION handler entry (L867)
  %t104 = call i64 @__ada_current_exception()
  %t105 = ptrtoint ptr @__exc.constraint_error to i64
  %t106 = icmp eq i64 %t104, %t105
  br i1 %t106, label %L873, label %L872
L873:
  ; [sparrow-open_telemetry.adb:381:16]
  ; CALL Warning
  ; apply Warning (procedure)
  %t107 = getelementptr [61 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %t107, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr @.bnd51, 1
  %t110 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t111 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t112 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t113 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t114 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t115 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  call void @sparrow__logs__warning_s3689801159({ptr, ptr} %fat.109, {ptr, ptr} %t110, {ptr, ptr} %t111, {ptr, ptr} %t112, {ptr, ptr} %t113, {ptr, ptr} %t114, {ptr, ptr} %t115)
  br label %L865
L872:
  call void @__ada_reraise()
  unreachable
L865:
  %ss.mark.held.116 = load { ptr, i64, i64 }, ptr %ss.mark.87
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.116)  ; secondary stack master left
  br label %L862
L864:
  br label %L862
  ; -- END IF
L862:
  ; [sparrow-open_telemetry.adb:384:7]
  ; CALL Start
  ; apply Start (procedure)
  ; [sparrow-open_telemetry.adb:384:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t118 = load {ptr, ptr}, ptr %service_s12943
  %a.bounds.119 = extractvalue {ptr, ptr} %t118, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %t124 = sext i32 %a1.first.121 to i64
  %t125 = sext i32 %a1.last.123 to i64
  %t126 = sub i64 %t125, %t124
  %t127 = add i64 %t126, 1
  %t128 = icmp sgt i64 %t124, %t125
  %t129 = select i1 %t128, i64 0, i64 %t127
  %t130 = add i32 0, 0
  %t132 = sext i32 %t130 to i64
  %t131 = icmp sgt i64 %t129, %t132
  %t133 = zext i1 %t131 to i8
  %t134 = icmp ne i8 %t133, 0
  br i1 %t134, label %L875, label %L876  ; IF expression condition
L875:
  %t135 = load {ptr, ptr}, ptr %service_s12943
  br label %L877
L877:
  br label %L874
L876:
  %t136 = load {ptr, ptr}, ptr %default_service_s12939
  br label %L878
L878:
  br label %L874
L874:
  %t137 = phi {ptr, ptr} [ %t135, %L877 ], [ %t136, %L878 ]
  ; [sparrow-open_telemetry.adb:385:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t139 = load {ptr, ptr}, ptr %traces_endpoint_s12941
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t151 = add i32 0, 0
  %t153 = sext i32 %t151 to i64
  %t152 = icmp sgt i64 %t150, %t153
  %t154 = zext i1 %t152 to i8
  %t155 = icmp ne i8 %t154, 0
  br i1 %t155, label %L880, label %L881  ; IF expression condition
L880:
  %t156 = load {ptr, ptr}, ptr %traces_endpoint_s12941
  br label %L882
L882:
  br label %L879
L881:
  ; apply Without_Slash (function)
  %t157 = load {ptr, ptr}, ptr %base_endpoint_s12942
  %t158 = call {ptr, ptr} @without_slash_s12946(ptr %__frame_base, {ptr, ptr} %t157)
  %t159 = getelementptr [10 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.160 = insertvalue {ptr, ptr} undef, ptr %t159, 0
  %fat.161 = insertvalue {ptr, ptr} %fat.data.160, ptr @.bnd52, 1
  %a.bounds.162 = extractvalue {ptr, ptr} %t158, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %a.data = extractvalue {ptr, ptr} %t158, 0
  %a.bounds.168 = extractvalue {ptr, ptr} %fat.161, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %a.data.173 = extractvalue {ptr, ptr} %fat.161, 0
  %t174 = sext i32 %a1.first.164 to i64
  %t175 = sext i32 %a1.last.166 to i64
  %t176 = sub i64 %t175, %t174
  %t177 = add i64 %t176, 1
  %t178 = icmp sgt i64 %t174, %t175
  %t179 = select i1 %t178, i64 0, i64 %t177
  %t180 = sext i32 %a1.first.170 to i64
  %t181 = sext i32 %a1.last.172 to i64
  %t182 = sub i64 %t181, %t180
  %t183 = add i64 %t182, 1
  %t184 = icmp sgt i64 %t180, %t181
  %t185 = select i1 %t184, i64 0, i64 %t183
  %t186 = add i64 %t179, %t185
  %t187 = icmp eq i64 %t179, 0
  %t188 = select i1 %t187, i32 %a1.first.170, i32 %a1.first.164  ; result low (null-left → right's low)
  %t189 = sext i32 %t188 to i64
  %t190 = add i64 %t189, %t186
  %t191 = sub i64 %t190, 1  ; low + total_len - 1
  %t192 = sext i32 %a1.last.172 to i64
  %t193 = select i1 %t187, i64 %t192, i64 %t191  ; result high (null-left → right's high)
  %t194 = icmp ne i64 %t186, 0
  %t196 = sext i32 2147483647 to i64
  %t197 = icmp sgt i64 %t193, %t196
  %t198 = and i1 %t197, %t194  ; upper-bound check (non-null result)
  br i1 %t198, label %L883, label %L884, !prof !0
L883:
  br label %L885
L885:
  %t199 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t199)  ; catenation result upper bound exceeds index subtype
  unreachable
L884:
  %a.block.bytes = add i64 %t186, 8  ; bounds and elements together
  %a.bounds.201 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.202 = getelementptr i8, ptr %a.bounds.201, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.202, ptr %a.data, i64 %t179, i1 false)
  %t203 = getelementptr i8, ptr %a.data.202, i64 %t179
  call void @llvm.memcpy.p0.p0.i64(ptr %t203, ptr %a.data.173, i64 %t185, i1 false)
  %t204 = trunc i64 %t193 to i32
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  store i32 %t188, ptr %a1.first.addr.205
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  store i32 %t204, ptr %a1.last.addr.206
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %a.data.202, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr %a.bounds.201, 1
  br label %L886
L886:
  br label %L879
L879:
  %t209 = phi {ptr, ptr} [ %t156, %L882 ], [ %fat.208, %L886 ]
  %t210 = load double, ptr %ratio_s12945
  ; apply Header_Lines_Of (function)
  ; apply Environment (function)
  %t211 = getelementptr [26 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.212 = insertvalue {ptr, ptr} undef, ptr %t211, 0
  %fat.213 = insertvalue {ptr, ptr} %fat.data.212, ptr @.bnd53, 1
  %t214 = call {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %fat.213)
  %t215 = call {ptr, ptr} @sparrow__open_telemetry__header_lines_of_s2511072277({ptr, ptr} %t214)
  %t216 = add i32 0, 4096
  %t217 = add i32 0, 512
  call void @sparrow__open_telemetry__start_s2379651875({ptr, ptr} %t137, {ptr, ptr} %t209, double %t210, {ptr, ptr} %t215, i32 %t216, i32 %t217)
  %ss.mark.held.218 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.218)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Without_Slash (nested)
  ; [sparrow-open_telemetry.adb:369:7]
; ============================================================
define internal {ptr, ptr} @without_slash_s12946(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %text_s12947 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12947
  ; [sparrow-open_telemetry.adb:370:10]
  ; RETURN from Without_Slash
  ; [sparrow-open_telemetry.adb:370:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %text_s12947
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = sext i32 %a1.first to i64
  %t13 = sext i32 %a1.last to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check892
Landthen_check892:
  br i1 %t22, label %Landthen_right890, label %Landthen_done891
Landthen_right890:
  ; apply Text (symbol)
  %t23 = load {ptr, ptr}, ptr %text_s12947
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %text_s12947
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.last = sext i32 %a1.last.34 to i64
  %t36 = sext i32 %a1.first.27 to i64
  %t37 = sext i32 %a1.last.29 to i64
  %index.offset = sub i64 %a.last, %t36  ; index - first
  %t39 = sub i64 %t37, %t36
  %t40 = add i64 %t39, 1
  %t41 = icmp slt i64 %t40, 1
  %index.room = select i1 %t41, i64 0, i64 %t40  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L893, label %L894, !prof !0
L893:
  br label %L895
L895:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; index check failed
  unreachable
L894:
  %t45 = sext i32 %a1.last.34 to i64
  %t46 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t45, %t46  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t50 = add i8 0, 47
  %t51 = icmp eq i8 %a.elt, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge896
Landthen_merge896:
  br label %Landthen_done891
Landthen_done891:
  %t54 = phi i1 [ false, %Landthen_check892 ], [ %t53, %Landthen_merge896 ]
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br i1 %t56, label %L897, label %L898  ; IF expression condition
L897:
  ; apply Text (symbol)
  %t57 = load {ptr, ptr}, ptr %text_s12947
  %a.data.58 = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t65 = load {ptr, ptr}, ptr %text_s12947
  %a.bounds.66 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %t70 = load {ptr, ptr}, ptr %text_s12947
  %a.bounds.71 = extractvalue {ptr, ptr} %t70, 1
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t74 = add i32 0, 1
  %t76 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.73, i32 %t74)
  %t77 = extractvalue {i32, i1} %t76, 0
  %t78 = extractvalue {i32, i1} %t76, 1
  br i1 %t78, label %L899, label %L900, !prof !0
L899:
  br label %L895  ; arithmetic overflow
L900:
  %t79 = icmp slt i32 %a1.first.68, %a1.first.61
  %t80 = icmp sgt i32 %a1.first.68, %a1.last.63
  %t81 = or i1 %t79, %t80
  %t82 = icmp slt i32 %t77, %a1.first.61
  %t83 = or i1 %t81, %t82
  %t84 = icmp sgt i32 %t77, %a1.last.63
  %t85 = or i1 %t83, %t84
  %t86 = icmp sle i32 %a1.first.68, %t77
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L901, label %L902, !prof !0
L901:
  br label %L895  ; slice bound outside array
L902:
  %t88 = sub i32 %a1.first.68, %a1.first.61
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.58, i32 %t88  ; &A (slice'FIRST)
  %a1.first.addr.91 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.68, ptr %a1.first.addr.91
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t77, ptr %a1.last.addr.92
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L903
L903:
  br label %L889
L898:
  %t95 = load {ptr, ptr}, ptr %text_s12947
  br label %L904
L904:
  br label %L889
L889:
  %t96 = phi {ptr, ptr} [ %fat, %L903 ], [ %t95, %L904 ]
  %a.data.97 = extractvalue {ptr, ptr} %t96, 0
  %a.bounds.98 = extractvalue {ptr, ptr} %t96, 1
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 0
  %a1.first.100 = load i32, ptr %a1.first.addr.99
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.102 = load i32, ptr %a1.last.addr.101
  %t103 = sext i32 %a1.first.100 to i64
  %t104 = sext i32 %a1.last.102 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = mul i64 %t108, 1
  %a.block.bytes = add i64 %t109, 8  ; bounds and elements together
  %a.bounds.111 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.112 = getelementptr i8, ptr %a.bounds.111, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.111, ptr %a.bounds.98, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.112, ptr %a.data.97, i64 %t109, i1 false)
  %fat.data.113 = insertvalue {ptr, ptr} undef, ptr %a.data.112, 0
  %fat.114 = insertvalue {ptr, ptr} %fat.data.113, ptr %a.bounds.111, 1
  ret {ptr, ptr} %fat.114
}


; ============================================================
; PROCEDURE Flush
  ; [sparrow-open_telemetry.adb:391:4]
; ============================================================
define void @sparrow__open_telemetry__flush_s3825267641() {
entry:
  %t16 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L906, label %L905, !prof !1  ; stack extent probe
L905:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L906
L906:
  ; [sparrow-open_telemetry.adb:392:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load ptr, ptr @sparrow__open_telemetry__running
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp ne ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L908, label %L909  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L908:
  ; [sparrow-open_telemetry.adb:393:10]
  ; CALL Want_Flush
  ; apply Want_Flush (procedure)
  %t10 = load i1, ptr @sparrow__open_telemetry__queue__want_flush_s3825267641.elab  ; access-before-elaboration flag of Want_Flush
  br i1 %t10, label %L911, label %L910, !prof !1
L910:
  br label %L912
L912:
  %t11 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t11)  ; subprogram body not yet elaborated
  unreachable
L911:
  %t13 = add i32 0, 0  ; static level
  %t14 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t13, ptr %t14 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t15 = call ptr @__ada_master_current()
  store ptr %t15, ptr %t16
  br label %L914
L916:
  %t17 = load ptr, ptr %t16
  call void @__ada_master_unwind(ptr %t17)
  br label %L915
L914:
  call void @sparrow__open_telemetry__queue__want_flush_s3825267641(ptr @sparrow__open_telemetry__queue)
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L913
L915:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  call void @__ada_reraise()
  unreachable
L913:
  ; [sparrow-open_telemetry.adb:394:10]
  ; CALL Wait_Flushed
  ; apply Wait_Flushed (symbol)
  ; Entry call: Wait_Flushed
  %t19 = call ptr @llvm.stacksave.p0()
  %t20 = inttoptr i64 0 to ptr  ; no parameters
  %t21 = add i32 0, 0  ; static level
  %t22 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t21, ptr %t22 monotonic, align 4  ; the level its bodies read
  %t23 = add i32 0, 1000  ; entry index (simple entry)
  %t24 = sext i32 %t23 to i64
  %t25 = add i64 0, 9223372036854775807  ; no deadline
  %t26 = call i8 @__ada_prot_entry_call(ptr @sparrow__open_telemetry__queue, i64 %t24, ptr %t20, i64 %t25)
  %t27 = load ptr, ptr @__self_task
  %t28 = icmp ne ptr %t27, null
  br i1 %t28, label %L919, label %L918
L919:
  %t29 = getelementptr i8, ptr %t27, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t30 = load atomic i8, ptr %t29 monotonic, align 1
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L920, label %L918, !prof !0
L920:
  br label %L921
L921:
  %t32 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t32)  ; an aborted task completes here, unwinding to its body
  unreachable
L918:
  call void @llvm.stackrestore.p0(ptr %t19)
  br label %L907
L909:
  br label %L907
  ; -- END IF
L907:
  ret void
}


; ============================================================
; PROCEDURE Stop
  ; [sparrow-open_telemetry.adb:398:4]
; ============================================================
define void @sparrow__open_telemetry__stop_s3825267641() {
entry:
  %t21 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L923, label %L922, !prof !1  ; stack extent probe
L922:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L923
L923:
  ; [sparrow-open_telemetry.adb:399:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load ptr, ptr @sparrow__open_telemetry__running
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp eq ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L925, label %L926  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L925:
  ; [sparrow-open_telemetry.adb:400:10]
  ; RETURN from Stop
  ret void
L926:
  br label %L924
  ; -- END IF
L924:
  ; [sparrow-open_telemetry.adb:402:7]
  ; CALL Set_Exporter
  ; apply Set_Exporter (procedure)
  %t10 = inttoptr i64 0 to ptr
  %t12 = icmp eq ptr %t10, null
  br i1 %t12, label %L928, label %L927
L927:
  %t13 = load {ptr, ptr}, ptr %t10
  br label %L929
L928:
  br label %L929
L929:
  %t11 = phi {ptr, ptr} [ %t13, %L927 ], [ zeroinitializer, %L928 ]
  call void @sparrow__http__spans__set_exporter_s2775160702({ptr, ptr} %t11, double 0x0000000000000000)
  ; [sparrow-open_telemetry.adb:403:7]
  ; CALL Close
  ; apply Close (procedure)
  %t15 = load i1, ptr @sparrow__open_telemetry__queue__close_s3825267641.elab  ; access-before-elaboration flag of Close
  br i1 %t15, label %L931, label %L930, !prof !1
L930:
  br label %L932
L932:
  %t16 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t16)  ; subprogram body not yet elaborated
  unreachable
L931:
  %t18 = add i32 0, 0  ; static level
  %t19 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t18, ptr %t19 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__open_telemetry__queue)
  %t20 = call ptr @__ada_master_current()
  store ptr %t20, ptr %t21
  br label %L934
L936:
  %t22 = load ptr, ptr %t21
  call void @__ada_master_unwind(ptr %t22)
  br label %L935
L934:
  call void @sparrow__open_telemetry__queue__close_s3825267641(ptr @sparrow__open_telemetry__queue)
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  br label %L933
L935:
  call void @__ada_prot_service(ptr @sparrow__open_telemetry__queue)
  call void @__ada_reraise()
  unreachable
L933:
  ; [sparrow-open_telemetry.adb:404:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L938
  ; -- loop header (L938)
L938:
  ; -- WHILE condition
  %t25 = load ptr, ptr @sparrow__open_telemetry__running
  %t26 = icmp eq ptr %t25, null
  br i1 %t26, label %L941, label %L942, !prof !0
L941:
  br label %L943
L943:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; access-to-object attribute prefix is null
  unreachable
L942:
  %t28 = load ptr, ptr @sparrow__open_telemetry__running
  %t29 = icmp eq ptr %t28, null
  br i1 %t29, label %L944, label %L945
L944:
  br label %L946
L945:
  %t30 = load ptr, ptr %t28  ; TCB from designated cell
  br label %L946
L946:
  %t31 = phi ptr [ null, %L944 ], [ %t30, %L945 ]
  %t32 = icmp eq ptr %t31, null
  br i1 %t32, label %L948, label %L947
L948:
  br label %L949
L947:
  %t33 = getelementptr i8, ptr %t31, i64 58  ; Task_Control_Block.TERMINATED
  %t34 = load i8, ptr %t33
  br label %L949
L949:
  %t24 = phi i8 [ 0, %L948 ], [ %t34, %L947 ]
  %t36 = icmp ne i8 %t24, 0
  %t37 = xor i1 %t36, 1
  %t35 = zext i1 %t37 to i8
  %t38 = icmp ne i8 %t35, 0
  br i1 %t38, label %L939, label %L940  ; WHILE cond -> body/exit
  ; -- loop body (L939)
L939:
  %t40 = fmul double 0x3F847AE147AE147B, 1.0e6
  %t41 = call i64 @llvm.fptosi.sat.i64.f64(double %t40)
  %t42 = call i64 @__ada_deadline(i64 %t41)
  %t43 = load ptr, ptr @__self_task
  %t44 = icmp ne ptr %t43, null
  br i1 %t44, label %L951, label %L950
L951:
  %t45 = getelementptr i8, ptr %t43, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t46 = load atomic i8, ptr %t45 monotonic, align 1
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L952, label %L950, !prof !0
L952:
  br label %L953
L953:
  %t48 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t48)  ; an aborted task completes here, unwinding to its body
  unreachable
L950:
  call void @__ada_delay(i64 %t42)
  %t49 = load ptr, ptr @__self_task
  %t50 = icmp ne ptr %t49, null
  br i1 %t50, label %L955, label %L954
L955:
  %t51 = getelementptr i8, ptr %t49, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t52 = load atomic i8, ptr %t51 monotonic, align 1
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L956, label %L954, !prof !0
L956:
  br label %L953  ; an aborted task completes here, unwinding to its body
L954:
  ; -- back to loop header
  br label %L938
  ; -- END LOOP (L940)
L940:
  ; [sparrow-open_telemetry.adb:407:7]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t55 = load ptr, ptr @sparrow__open_telemetry__running
  %t56 = icmp eq ptr %t55, null
  br i1 %t56, label %L957, label %L958
L958:
  br label %L957
L957:
  store ptr null, ptr @sparrow__open_telemetry__running
  ret void
}


; ============================================================
; FUNCTION Is_Running
  ; [sparrow-open_telemetry.adb:410:4]
; ============================================================
define i8 @sparrow__open_telemetry__is_running_s2215151940() inlinehint nounwind uwtable {
entry:
  ; [sparrow-open_telemetry.adb:410:51]
  ; RETURN from Is_Running
  %t5 = load ptr, ptr @sparrow__open_telemetry__running
  %t6 = inttoptr i64 0 to ptr
  %t7 = icmp ne ptr %t5, %t6
  %t8 = zext i1 %t7 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t8
}


; Package body elaboration
define void @sparrow__open_telemetry___elab() {
entry:
  %t15 = alloca i32, align 8  ; the result came back as a value
  %t33 = alloca i32, align 8  ; the result came back as a value
  %t51 = alloca i32, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L962, label %L961, !prof !1  ; stack extent probe
L961:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L962
L962:
  ; elaborate Exported
  %t6 = getelementptr i8, ptr @sparrow__open_telemetry__exported, i64 0
  ; apply New_Counter (function)
  %t7 = getelementptr [43 x i8], ptr @.str53, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd54, 1
  %t10 = getelementptr [29 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.11 = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat.12 = insertvalue {ptr, ptr} %fat.data.11, ptr @.bnd55, 1
  %t13 = load {ptr, ptr}, ptr @sparrow__metrics__no_labels
  %t14 = call i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr} %fat, {ptr, ptr} %fat.12, {ptr, ptr} %t13)
  store i32 %t14, ptr %t15, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %t15, i64 4, i1 false)
  ; elaborate Dropped_Full
  %t18 = getelementptr i8, ptr @sparrow__open_telemetry__dropped_full, i64 0
  ; apply New_Counter (function)
  %t19 = getelementptr [42 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd56, 1
  %t22 = getelementptr [30 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.23 = insertvalue {ptr, ptr} undef, ptr %t22, 0
  %fat.24 = insertvalue {ptr, ptr} %fat.data.23, ptr @.bnd57, 1
  ; apply Label (function)
  %t25 = getelementptr [6 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.26 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.27 = insertvalue {ptr, ptr} %fat.data.26, ptr @.bnd58, 1
  %t28 = getelementptr [10 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr @.bnd59, 1
  %t31 = call {ptr, ptr} @sparrow__metrics__label_s3370258454({ptr, ptr} %fat.27, {ptr, ptr} %fat.30)
  %t32 = call i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr} %fat.21, {ptr, ptr} %fat.24, {ptr, ptr} %t31)
  store i32 %t32, ptr %t33, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t18, ptr %t33, i64 4, i1 false)
  ; elaborate Dropped_Failed
  %t36 = getelementptr i8, ptr @sparrow__open_telemetry__dropped_failed, i64 0
  ; apply New_Counter (function)
  %t37 = getelementptr [42 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.38 = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat.39 = insertvalue {ptr, ptr} %fat.data.38, ptr @.bnd60, 1
  %t40 = getelementptr [30 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.41 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.42 = insertvalue {ptr, ptr} %fat.data.41, ptr @.bnd61, 1
  ; apply Label (function)
  %t43 = getelementptr [6 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.44 = insertvalue {ptr, ptr} undef, ptr %t43, 0
  %fat.45 = insertvalue {ptr, ptr} %fat.data.44, ptr @.bnd62, 1
  %t46 = getelementptr [11 x i8], ptr @.str62, i64 0, i64 0
  %fat.data.47 = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat.48 = insertvalue {ptr, ptr} %fat.data.47, ptr @.bnd63, 1
  %t49 = call {ptr, ptr} @sparrow__metrics__label_s3370258454({ptr, ptr} %fat.45, {ptr, ptr} %fat.48)
  %t50 = call i32 @sparrow__metrics__new_counter_s3888113420({ptr, ptr} %fat.39, {ptr, ptr} %fat.42, {ptr, ptr} %t49)
  store i32 %t50, ptr %t51, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t36, ptr %t51, i64 4, i1 false)
  ; elaborate Service_Name
  %t53 = getelementptr i8, ptr @sparrow__open_telemetry__service_name, i64 0
  %t54 = inttoptr i64 0 to ptr
  %t55 = getelementptr i8, ptr %t53, i64 4  ; Data default
  %t57 = icmp eq ptr %t54, null
  br i1 %t57, label %L964, label %L963
L963:
  %t58 = load {ptr, ptr}, ptr %t54
  br label %L965
L964:
  br label %L965
L965:
  %t56 = phi {ptr, ptr} [ %t58, %L963 ], [ zeroinitializer, %L964 ]
  store {ptr, ptr} %t56, ptr %t55
  %t59 = add i32 0, 0
  %t62 = icmp sge i32 %t59, 0
  %t63 = icmp sle i32 %t59, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L967, label %L966, !prof !1
L966:
  br label %L968
L968:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t65)  ; bound check
  unreachable
L967:
  %t66 = getelementptr i8, ptr %t53, i64 20  ; Last default
  store i32 %t59, ptr %t66
  ; controlled Service_Name
  call void @sparrow__strings__str_unbound.initialize(ptr @sparrow__open_telemetry__service_name)
  ; elaborate Url
  %t68 = getelementptr i8, ptr @sparrow__open_telemetry__url, i64 0
  %t69 = inttoptr i64 0 to ptr
  %t70 = getelementptr i8, ptr %t68, i64 4  ; Data default
  %t72 = icmp eq ptr %t69, null
  br i1 %t72, label %L970, label %L969
L969:
  %t73 = load {ptr, ptr}, ptr %t69
  br label %L971
L970:
  br label %L971
L971:
  %t71 = phi {ptr, ptr} [ %t73, %L969 ], [ zeroinitializer, %L970 ]
  store {ptr, ptr} %t71, ptr %t70
  %t74 = add i32 0, 0
  %t77 = icmp sge i32 %t74, 0
  %t78 = icmp sle i32 %t74, 2147483647
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L973, label %L972, !prof !1
L972:
  br label %L968  ; bound check
L973:
  %t80 = getelementptr i8, ptr %t68, i64 20  ; Last default
  store i32 %t74, ptr %t80
  ; controlled Url
  call void @sparrow__strings__str_unbound.initialize(ptr @sparrow__open_telemetry__url)
  ; elaborate Header_Lines
  %t82 = getelementptr i8, ptr @sparrow__open_telemetry__header_lines, i64 0
  %t83 = inttoptr i64 0 to ptr
  %t84 = getelementptr i8, ptr %t82, i64 4  ; Data default
  %t86 = icmp eq ptr %t83, null
  br i1 %t86, label %L975, label %L974
L974:
  %t87 = load {ptr, ptr}, ptr %t83
  br label %L976
L975:
  br label %L976
L976:
  %t85 = phi {ptr, ptr} [ %t87, %L974 ], [ zeroinitializer, %L975 ]
  store {ptr, ptr} %t85, ptr %t84
  %t88 = add i32 0, 0
  %t91 = icmp sge i32 %t88, 0
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L978, label %L977, !prof !1
L977:
  br label %L968  ; bound check
L978:
  %t94 = getelementptr i8, ptr %t82, i64 20  ; Last default
  store i32 %t88, ptr %t94
  ; controlled Header_Lines
  call void @sparrow__strings__str_unbound.initialize(ptr @sparrow__open_telemetry__header_lines)
  ; elaborate Queue
  %t96 = getelementptr i8, ptr @sparrow__open_telemetry__queue, i64 0
  call void @__ada_prot_init(ptr %t96, ptr null, ptr @__prot.sparrow__open_telemetry__queue.entries)
  %t97 = add i32 0, 1
  %t100 = icmp sge i32 %t97, 1
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L980, label %L979, !prof !1
L979:
  br label %L968  ; bound check
L980:
  %t103 = getelementptr i8, ptr %t96, i64 64  ; Head default
  store i32 %t97, ptr %t103
  %t104 = add i32 0, 0
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L982, label %L981, !prof !1
L981:
  br label %L968  ; bound check
L982:
  %t110 = getelementptr i8, ptr %t96, i64 68  ; Count default
  store i32 %t104, ptr %t110
  %t111 = add i32 0, 1
  %t114 = icmp sge i32 %t111, 1
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L984, label %L983, !prof !1
L983:
  br label %L968  ; bound check
L984:
  %t117 = getelementptr i8, ptr %t96, i64 72  ; Batch_Length default
  store i32 %t111, ptr %t117
  %t119 = getelementptr i8, ptr %t96, i64 76  ; Closing default
  store i8 0, ptr %t119
  %t121 = getelementptr i8, ptr %t96, i64 77  ; Flush_Wanted default
  store i8 0, ptr %t121
  %t123 = getelementptr i8, ptr %t96, i64 78  ; Sender_Gone default
  store i8 1, ptr %t123
  %t124 = getelementptr i8, ptr %t96, i64 48  ; Ring
  store {ptr, ptr} zeroinitializer, ptr %t124  ; access default = null
  store i1 true, ptr @sparrow__open_telemetry__queue__open_s3593564459.elab  ; Open body elaborated
  store i1 true, ptr @sparrow__open_telemetry__queue__push_s4011816281.elab  ; Push body elaborated
  store i1 true, ptr @sparrow__open_telemetry__queue__take_s2619087939.elab  ; Take body elaborated
  store i1 true, ptr @sparrow__open_telemetry__queue__want_flush_s3825267641.elab  ; Want_Flush body elaborated
  store i1 true, ptr @sparrow__open_telemetry__queue__done_sending_s3825267641.elab  ; Done_Sending body elaborated
  store i1 true, ptr @sparrow__open_telemetry__queue__close_s3825267641.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__open_telemetry__queue__sender_ended_s3825267641.elab  ; Sender_Ended body elaborated
  store i1 true, ptr @sparrow__open_telemetry__queue__finished_s2215151940.elab  ; Finished body elaborated
  ; elaborate Failing
  store i8 0, ptr @sparrow__open_telemetry__failing
  store i1 true, ptr @sparrow__open_telemetry__sender.elab  ; Sender body elaborated
  store i1 true, ptr @sparrow__open_telemetry__start_s2379651875.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__open_telemetry__start_from_environment_s3462114318.elab  ; Start_From_Environment body elaborated
  store i1 true, ptr @sparrow__open_telemetry__flush_s3825267641.elab  ; Flush body elaborated
  store i1 true, ptr @sparrow__open_telemetry__stop_s3825267641.elab  ; Stop body elaborated
  store i1 true, ptr @sparrow__open_telemetry__is_running_s2215151940.elab  ; Is_Running body elaborated
  store i1 true, ptr @sparrow__open_telemetry.elab  ; Open_Telemetry body elaborated
  ret void
}


define void @sparrow__open_telemetry___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 3, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L985
L987:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L986
L985:
  br label %L989
L989:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L990 [ i32 1, label %L991 i32 2, label %L992 i32 3, label %L993 ]
L993:
  store i32 2, ptr %t1
  invoke void @sparrow__strings__str_unbound.finalize(ptr @sparrow__open_telemetry__header_lines)
          to label %L994 unwind label %L988
L994:
  br label %L989
L992:
  store i32 1, ptr %t1
  invoke void @sparrow__strings__str_unbound.finalize(ptr @sparrow__open_telemetry__url)
          to label %L995 unwind label %L988
L995:
  br label %L989
L991:
  store i32 0, ptr %t1
  invoke void @sparrow__strings__str_unbound.finalize(ptr @sparrow__open_telemetry__service_name)
          to label %L996 unwind label %L988
L996:
  br label %L989
L988:
  %t12 = landingpad { ptr, i32 }
          cleanup
  br label %L987
L986:
  store i8 1, ptr @__finalize_failed
  br label %L989
L990:
  %t13 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L997, label %L998, !prof !0
L997:
  br label %L999
L999:
  %t15 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t15)  ; a Finalize propagated an exception
  unreachable
L998:
  ret void
}

; String constants
@sparrow__open_telemetry.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__start_s2379651875.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__start_from_environment_s3462114318.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__flush_s3825267641.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__stop_s3825267641.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__is_running_s2215151940.elab = linkonce_odr global i1 false
@__prot.sparrow__open_telemetry__queue.entries = internal constant [2 x { ptr, ptr }] [{ ptr, ptr } { ptr @sparrow__open_telemetry__queue__wait_work_s12796.bar, ptr @sparrow__open_telemetry__queue__wait_work_s12796.ent }, { ptr, ptr } { ptr @sparrow__open_telemetry__queue__wait_flushed_s12799.bar, ptr @sparrow__open_telemetry__queue__wait_flushed_s12799.ent }]
@sparrow__open_telemetry__queue__open_s3593564459.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__queue__push_s4011816281.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__queue__take_s2619087939.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__queue__want_flush_s3825267641.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__queue__done_sending_s3825267641.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__queue__close_s3825267641.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__queue__sender_ended_s3825267641.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__queue__finished_s2215151940.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__open_telemetry__span_array_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__open_telemetry__span_array_access
@sparrow__open_telemetry__enqueue_s3734746384.elab = linkonce_odr global i1 false
@sparrow__open_telemetry__image_s3903280918.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__open_telemetry__attribute_s3614597685.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [3 x i8] c"key", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [5 x i8] c"value", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [11 x i8] c"stringValue", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@sparrow__open_telemetry__attribute_s3561130044.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [3 x i8] c"key", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [5 x i8] c"value", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [8 x i8] c"intValue", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@sparrow__open_telemetry__write_span_s3682499208.elab = linkonce_odr global i1 false
@.str7 = private unnamed_addr constant [7 x i8] c"traceId", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [6 x i8] c"spanId", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [12 x i8] c"parentSpanId", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [4 x i8] c"kind", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [17 x i8] c"startTimeUnixNano", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [15 x i8] c"endTimeUnixNano", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [10 x i8] c"attributes", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [19 x i8] c"http.request.method", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.enum_lit1_0 = private unnamed_addr constant [4 x i8] c"GET\00"
@.enum_lit1_1 = private unnamed_addr constant [5 x i8] c"HEAD\00"
@.enum_lit1_2 = private unnamed_addr constant [5 x i8] c"POST\00"
@.enum_lit1_3 = private unnamed_addr constant [4 x i8] c"PUT\00"
@.enum_lit1_4 = private unnamed_addr constant [6 x i8] c"PATCH\00"
@.enum_lit1_5 = private unnamed_addr constant [7 x i8] c"DELETE\00"
@.enum_lit1_6 = private unnamed_addr constant [8 x i8] c"OPTIONS\00"
@.enum_lit1_7 = private unnamed_addr constant [6 x i8] c"OTHER\00"
@.enum_lit1 = private unnamed_addr constant [8 x {ptr, i32}] [{ptr, i32} {ptr @.enum_lit1_0, i32 3}, {ptr, i32} {ptr @.enum_lit1_1, i32 4}, {ptr, i32} {ptr @.enum_lit1_2, i32 4}, {ptr, i32} {ptr @.enum_lit1_3, i32 3}, {ptr, i32} {ptr @.enum_lit1_4, i32 5}, {ptr, i32} {ptr @.enum_lit1_5, i32 6}, {ptr, i32} {ptr @.enum_lit1_6, i32 7}, {ptr, i32} {ptr @.enum_lit1_7, i32 5}]
@.str16 = private unnamed_addr constant [10 x i8] c"http.route", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [8 x i8] c"url.path", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [25 x i8] c"http.response.status_code", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [6 x i8] c"status", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [4 x i8] c"code", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__open_telemetry__write_request_s2249452800.elab = linkonce_odr global i1 false
@__rt_cbnd_1 = internal global i64 zeroinitializer
@.str21 = private unnamed_addr constant [13 x i8] c"resourceSpans", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [8 x i8] c"resource", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [10 x i8] c"attributes", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [12 x i8] c"service.name", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [18 x i8] c"telemetry.sdk.name", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [7 x i8] c"sparrow", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [22 x i8] c"telemetry.sdk.language", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [3 x i8] c"ada", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [10 x i8] c"scopeSpans", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [5 x i8] c"scope", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [7 x i8] c"sparrow", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [5 x i8] c"spans", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@sparrow__open_telemetry__send_s3595733618.elab = linkonce_odr global i1 false
@.str34 = private unnamed_addr constant [16 x i8] c"application/json", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [23 x i8] c"the collector answered ", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [24 x i8] c"trace export works again", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [8 x i8] c"endpoint", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [53 x i8] c"trace export failed; spans are dropped until it works", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 53]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [8 x i8] c"endpoint", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@sparrow__open_telemetry__sender.elab = linkonce_odr global i1 false
@.str41 = private unnamed_addr constant [20 x i8] c"trace export stopped", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@__ada_pool.sparrow__open_telemetry__sender_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__open_telemetry__sender_access
@__task_name.1 = private unnamed_addr constant [30 x i8] c"sparrow.open_telemetry.sender\00"
@sparrow__open_telemetry__header_lines_of_s2511072277.elab = linkonce_odr global i1 false
@.str43 = private unnamed_addr constant [1 x i8] c",", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [1 x i8] c"=", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [34 x i8] c"OTEL_EXPORTER_OTLP_TRACES_ENDPOINT", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [27 x i8] c"OTEL_EXPORTER_OTLP_ENDPOINT", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [17 x i8] c"OTEL_SERVICE_NAME", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [23 x i8] c"OTEL_TRACES_SAMPLER_ARG", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@without_slash_s12946.elab = linkonce_odr global i1 false
@.str50 = private unnamed_addr constant [61 x i8] c"OTEL_TRACES_SAMPLER_ARG is not a number; sampling every trace", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 61]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [10 x i8] c"/v1/traces", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [26 x i8] c"OTEL_EXPORTER_OTLP_HEADERS", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [43 x i8] c"sparrow_open_telemetry_spans_exported_total", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 43]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [29 x i8] c"Spans the collector accepted.", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [42 x i8] c"sparrow_open_telemetry_spans_dropped_total", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 42]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [30 x i8] c"Spans not exported, by reason.", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [6 x i8] c"reason", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [10 x i8] c"queue_full", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [42 x i8] c"sparrow_open_telemetry_spans_dropped_total", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 42]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [30 x i8] c"Spans not exported, by reason.", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [6 x i8] c"reason", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [11 x i8] c"send_failed", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims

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


; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:43:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:45:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:47:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:50:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:52:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:54:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:56:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:58:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:61:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:63:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:65:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:67:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:69:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:72:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:74:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:76:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:78:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:80:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:83:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:85:3]
; Spec-only package elaboration
define linkonce_odr void @ada___elab() nounwind uwtable {
entry:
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
  br i1 %stack.fits, label %L1545, label %L1544, !prof !1  ; stack extent probe
L1544:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1545
L1545:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1547, label %L1546, !prof !1
L1546:
  br label %L1548
L1548:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1547:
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
define linkonce_odr void @sparrow__client__response.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1591
L1593:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1592
L1591:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1595 unwind label %L1594
L1595:
  br label %L1596
L1594:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1593
L1592:
  store i8 1, ptr @__finalize_failed
  br label %L1596
L1596:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

define linkonce_odr void @sparrow__client__response.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1597
L1599:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1598
L1597:
  invoke void @sparrow__client__finalize_s2589919862(ptr %t1)
          to label %L1601 unwind label %L1600
L1601:
  br label %L1602
L1600:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1599
L1598:
  store i8 1, ptr @__finalize_failed
  br label %L1602
L1602:
  ret void
}

declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__client__finalize_s2589919862(ptr nonnull dereferenceable(1677))  ; SEPARATE-boundary callee
define linkonce_odr void @sparrow__open_telemetry__enqueue_s3734746384.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(768) %p0) {
  tail call void @sparrow__open_telemetry__enqueue_s3734746384(ptr nonnull readonly dereferenceable(768) %p0)
  ret void
}
!7 = !{i8 0, i8 3}
