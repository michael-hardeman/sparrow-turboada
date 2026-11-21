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
declare i32 @snprintf (ptr noalias nocapture writeonly, i64, ptr nocapture readonly, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare ptr @dlopen (ptr, i32)
declare ptr @dlsym (ptr, ptr)
declare i64 @readlink (ptr, ptr, i64)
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
declare float @llvm.fabs.f32 (float)
declare double @llvm.fabs.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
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

; ---- Exception occurrences: the message of the current one, the
;      unhandled report's layout, and Ada.Exceptions over the copies
;      an Exception_Occurrence holds ----
@__exception_message = linkonce_odr thread_local(initialexec) global [201 x i8] zeroinitializer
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

define linkonce_odr void @__ada_pend_message({ptr, ptr} %message) nounwind {
entry:
  %data = extractvalue {ptr, ptr} %message, 0
  %message_bptr = extractvalue {ptr, ptr} %message, 1
  %low_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 0
  %low = load i32, ptr %low_gep
  %high_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 1
  %high = load i32, ptr %high_gep
  %low64 = sext i32 %low to i64
  %high64 = sext i32 %high to i64
  %span = sub i64 %high64, %low64
  %length = add i64 %span, 1
  call void @__ada_pend_text(ptr %data, i64 %length)
  ret void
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

@__ada_dynamic_self = linkonce_odr constant [15 x i8] c"/proc/self/exe\00"
@__ada_dynamic_join = linkonce_odr constant [5 x i8] c"%s%s\00"
@__ada_dynamic_missing = linkonce_odr constant [34 x i8] c"%s is in none of the libraries %s\00"

define linkonce_odr void @__ada_dynamic_directory(ptr %buffer) nounwind {
entry:
  store i8 0, ptr %buffer
  %length = call i64 @readlink(ptr @__ada_dynamic_self, ptr %buffer, i64 4096)
  %some = icmp sgt i64 %length, 0
  %fits = icmp slt i64 %length, 4096
  %usable = and i1 %some, %fits
  br i1 %usable, label %ended, label %none
ended:
  %end = getelementptr i8, ptr %buffer, i64 %length
  store i8 0, ptr %end
  br label %back
back:
  %at = phi i64 [ %length, %ended ], [ %before, %next ]
  %exhausted = icmp eq i64 %at, 0
  br i1 %exhausted, label %none, label %test
test:
  %before = sub i64 %at, 1
  %byte_at = getelementptr i8, ptr %buffer, i64 %before
  %byte = load i8, ptr %byte_at
  %separates = icmp eq i8 %byte, 47
  br i1 %separates, label %cut, label %next
next:
  br label %back
cut:
  %after = getelementptr i8, ptr %buffer, i64 %at
  store i8 0, ptr %after
  ret void
none:
  store i8 0, ptr %buffer
  ret void
}

define linkonce_odr void @__ada_dynamic_open(ptr %library) nounwind {
entry:
  %directory = alloca [4096 x i8], align 1
  %path = alloca [4096 x i8], align 1
  call void @__ada_dynamic_directory(ptr %directory)
  %files_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 0
  %files = load ptr, ptr %files_at
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %lead = load i8, ptr %directory
  %has_directory = icmp ne i8 %lead, 0
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i_next, %stored ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %one, label %done
one:
  %file_at = getelementptr ptr, ptr %files, i64 %i
  %file = load ptr, ptr %file_at
  %first = load i8, ptr %file
  %absolute = icmp eq i8 %first, 47
  %relative = xor i1 %absolute, true
  %beside = and i1 %relative, %has_directory
  br i1 %beside, label %local, label %system
local:
  %joined = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %path, i64 4096, ptr @__ada_dynamic_join, ptr %directory, ptr %file)
  %near = call ptr @dlopen(ptr %path, i32 2)
  %found_near = icmp ne ptr %near, null
  br i1 %found_near, label %stored, label %system
system:
  %far = call ptr @dlopen(ptr %file, i32 2)
  br label %stored
stored:
  %handle = phi ptr [ %near, %local ], [ %far, %system ]
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  store atomic ptr %handle, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  br label %loop
done:
  ret void
}

define linkonce_odr ptr @__ada_dynamic_find(ptr %library, ptr %name) nounwind {
entry:
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %resolvers_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 2
  %resolvers = load ptr, ptr %resolvers_at
  %resolver_count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 5
  %resolver_count = load i64, ptr %resolver_count_at
  br label %plain
plain:
  %i = phi i64 [ 0, %entry ], [ %i_next, %plain_next ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %plain_one, label %resolve
plain_one:
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  %handle = load atomic ptr, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  %opened = icmp ne ptr %handle, null
  br i1 %opened, label %plain_look, label %plain_next
plain_look:
  %plain_found = call ptr @dlsym(ptr %handle, ptr %name)
  %plain_hit = icmp ne ptr %plain_found, null
  br i1 %plain_hit, label %plain_done, label %plain_next
plain_next:
  br label %plain
plain_done:
  ret ptr %plain_found
resolve:
  br label %resolver
resolver:
  %j = phi i64 [ 0, %resolve ], [ %j_next, %resolver_next ]
  %more_resolvers = icmp slt i64 %j, %resolver_count
  br i1 %more_resolvers, label %resolver_one, label %missing
resolver_one:
  %resolver_name_at = getelementptr ptr, ptr %resolvers, i64 %j
  %resolver_name = load ptr, ptr %resolver_name_at
  %j_next = add i64 %j, 1
  br label %holder
holder:
  %k = phi i64 [ 0, %resolver_one ], [ %k_next, %holder_next ]
  %more_holders = icmp slt i64 %k, %count
  br i1 %more_holders, label %holder_one, label %resolver_next
holder_one:
  %holder_at = getelementptr ptr, ptr %handles, i64 %k
  %holding = load atomic ptr, ptr %holder_at monotonic, align 8
  %k_next = add i64 %k, 1
  %holder_open = icmp ne ptr %holding, null
  br i1 %holder_open, label %holder_look, label %holder_next
holder_look:
  %resolver_function = call ptr @dlsym(ptr %holding, ptr %resolver_name)
  %has_resolver = icmp ne ptr %resolver_function, null
  br i1 %has_resolver, label %ask, label %holder_next
ask:
  %resolved = call ptr %resolver_function(ptr %name)
  %resolved_word = ptrtoint ptr %resolved to i64
  %above_codes = icmp ugt i64 %resolved_word, 3
  %not_all_ones = icmp ne i64 %resolved_word, -1
  %plausible = and i1 %above_codes, %not_all_ones
  br i1 %plausible, label %resolved_done, label %holder_next
resolved_done:
  ret ptr %resolved
holder_next:
  br label %holder
resolver_next:
  br label %resolver
missing:
  ret ptr null
}

define linkonce_odr ptr @__ada_dynamic_bind(ptr %library, ptr %name, ptr %slot) uwtable {
entry:
  %message = alloca [256 x i8], align 1
  %opened_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 6
  %state = load atomic i32, ptr %opened_at acquire, align 4
  %ready = icmp eq i32 %state, 1
  br i1 %ready, label %look, label %claim
claim:
  %swap = cmpxchg ptr %opened_at, i32 0, i32 2 acquire acquire
  %won = extractvalue { i32, i1 } %swap, 1
  br i1 %won, label %open, label %wait
open:
  call void @__ada_dynamic_open(ptr %library)
  store atomic i32 1, ptr %opened_at release, align 4
  br label %look
wait:
  %seen = load atomic i32, ptr %opened_at acquire, align 4
  %settled = icmp eq i32 %seen, 1
  br i1 %settled, label %look, label %pause
pause:
  call void @__ada_cpu_relax()
  br label %wait
look:
  %found = call ptr @__ada_dynamic_find(ptr %library, ptr %name)
  %absent = icmp eq ptr %found, null
  br i1 %absent, label %refuse, label %keep
keep:
  store atomic ptr %found, ptr %slot release, align 8
  ret ptr %found
refuse:
  %spelled_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 3
  %spelled = load ptr, ptr %spelled_at
  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %message, i64 256, ptr @__ada_dynamic_missing, ptr %name, ptr %spelled)
  %length = call i64 @strlen(ptr %message)
  call void @__ada_pend_text(ptr %message, i64 %length)
  %program_error = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %program_error)
  unreachable
}

@sparrow__postgres.dl.file.0 = linkonce_odr constant [11 x i8] c"libpq.so.5\00"
@sparrow__postgres.dl.file.1 = linkonce_odr constant [9 x i8] c"libpq.so\00"
@sparrow__postgres.dl.file.2 = linkonce_odr constant [10 x i8] c"libpq.dll\00"
@sparrow__postgres.dl.file.3 = linkonce_odr constant [14 x i8] c"libpq.5.dylib\00"
@sparrow__postgres.dl.spelled = linkonce_odr constant [47 x i8] c"libpq.so.5, libpq.so, libpq.dll, libpq.5.dylib\00"
@sparrow__postgres.dl.files = linkonce_odr constant [4 x ptr] [ptr @sparrow__postgres.dl.file.0, ptr @sparrow__postgres.dl.file.1, ptr @sparrow__postgres.dl.file.2, ptr @sparrow__postgres.dl.file.3]
@sparrow__postgres.dl.handles = linkonce_odr global [4 x ptr] zeroinitializer, align 8
@sparrow__postgres.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__postgres.dl.files, ptr @sparrow__postgres.dl.handles, ptr null, ptr @sparrow__postgres.dl.spelled, i64 4, i64 0, i32 0 }, align 8
@sparrow__postgres__pqerrormessage_s2657558939.name = linkonce_odr constant [15 x i8] c"PQerrorMessage\00"
@sparrow__postgres__pqerrormessage_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqerrormessage_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqerrormessage_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqerrormessage_s2657558939.name, ptr @sparrow__postgres__pqerrormessage_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__postgres__pqconninfoparse_s2578621313.name = linkonce_odr constant [16 x i8] c"PQconninfoParse\00"
@sparrow__postgres__pqconninfoparse_s2578621313.entry = linkonce_odr global ptr null, align 8
define linkonce_odr ptr @sparrow__postgres__pqconninfoparse_s2578621313(i64 %p0, ptr %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqconninfoparse_s2578621313.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqconninfoparse_s2578621313.name, ptr @sparrow__postgres__pqconninfoparse_s2578621313.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call ptr %target(i64 %p0, ptr %p1)
  ret ptr %result
}

@sparrow__postgres__pqfreemem_s3976579171.name = linkonce_odr constant [10 x i8] c"PQfreemem\00"
@sparrow__postgres__pqfreemem_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__postgres__pqfreemem_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqfreemem_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqfreemem_s3976579171.name, ptr @sparrow__postgres__pqfreemem_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__postgres__pqconninfofree_s2909411809.name = linkonce_odr constant [15 x i8] c"PQconninfoFree\00"
@sparrow__postgres__pqconninfofree_s2909411809.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__postgres__pqconninfofree_s2909411809(ptr %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqconninfofree_s2909411809.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqconninfofree_s2909411809.name, ptr @sparrow__postgres__pqconninfofree_s2909411809.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(ptr %p0)
  ret void
}

@sparrow__postgres__pqconnectdbparams_s3251094654.name = linkonce_odr constant [18 x i8] c"PQconnectdbParams\00"
@sparrow__postgres__pqconnectdbparams_s3251094654.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqconnectdbparams_s3251094654(i64 %p0, i64 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqconnectdbparams_s3251094654.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqconnectdbparams_s3251094654.name, ptr @sparrow__postgres__pqconnectdbparams_s3251094654.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1, i32 %p2)
  ret i64 %result
}

@sparrow__postgres__pqstatus_s2296585664.name = linkonce_odr constant [9 x i8] c"PQstatus\00"
@sparrow__postgres__pqstatus_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqstatus_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqstatus_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqstatus_s2296585664.name, ptr @sparrow__postgres__pqstatus_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqfinish_s3976579171.name = linkonce_odr constant [9 x i8] c"PQfinish\00"
@sparrow__postgres__pqfinish_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__postgres__pqfinish_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqfinish_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqfinish_s3976579171.name, ptr @sparrow__postgres__pqfinish_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__postgres__pqcmdtuples_s2657558939.name = linkonce_odr constant [12 x i8] c"PQcmdTuples\00"
@sparrow__postgres__pqcmdtuples_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqcmdtuples_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqcmdtuples_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqcmdtuples_s2657558939.name, ptr @sparrow__postgres__pqcmdtuples_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__postgres__pqresultstatus_s2296585664.name = linkonce_odr constant [15 x i8] c"PQresultStatus\00"
@sparrow__postgres__pqresultstatus_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqresultstatus_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqresultstatus_s2296585664.name, ptr @sparrow__postgres__pqresultstatus_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqresulterrorfield_s3292390774.name = linkonce_odr constant [19 x i8] c"PQresultErrorField\00"
@sparrow__postgres__pqresulterrorfield_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqresulterrorfield_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqresulterrorfield_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqresulterrorfield_s3292390774.name, ptr @sparrow__postgres__pqresulterrorfield_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

@sparrow__postgres__pqclear_s3976579171.name = linkonce_odr constant [8 x i8] c"PQclear\00"
@sparrow__postgres__pqclear_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__postgres__pqclear_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqclear_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqclear_s3976579171.name, ptr @sparrow__postgres__pqclear_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__postgres__pqprepare_s3583248820.name = linkonce_odr constant [10 x i8] c"PQprepare\00"
@sparrow__postgres__pqprepare_s3583248820.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqprepare_s3583248820(i64 %p0, i64 %p1, i64 %p2, i32 %p3, i64 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqprepare_s3583248820.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqprepare_s3583248820.name, ptr @sparrow__postgres__pqprepare_s3583248820.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1, i64 %p2, i32 %p3, i64 %p4)
  ret i64 %result
}

@sparrow__postgres__pqdescribeprepared_s3188122551.name = linkonce_odr constant [19 x i8] c"PQdescribePrepared\00"
@sparrow__postgres__pqdescribeprepared_s3188122551.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqdescribeprepared_s3188122551(i64 %p0, i64 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqdescribeprepared_s3188122551.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqdescribeprepared_s3188122551.name, ptr @sparrow__postgres__pqdescribeprepared_s3188122551.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1)
  ret i64 %result
}

@sparrow__postgres__pqnparams_s2296585664.name = linkonce_odr constant [10 x i8] c"PQnparams\00"
@sparrow__postgres__pqnparams_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqnparams_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqnparams_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqnparams_s2296585664.name, ptr @sparrow__postgres__pqnparams_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqparamtype_s2986381035.name = linkonce_odr constant [12 x i8] c"PQparamtype\00"
@sparrow__postgres__pqparamtype_s2986381035.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqparamtype_s2986381035(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqparamtype_s2986381035.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqparamtype_s2986381035.name, ptr @sparrow__postgres__pqparamtype_s2986381035.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__postgres__pqexec_s3188122551.name = linkonce_odr constant [7 x i8] c"PQexec\00"
@sparrow__postgres__pqexec_s3188122551.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqexec_s3188122551(i64 %p0, i64 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqexec_s3188122551.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqexec_s3188122551.name, ptr @sparrow__postgres__pqexec_s3188122551.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1)
  ret i64 %result
}

@sparrow__postgres__pqsendqueryprepared_s2801304596.name = linkonce_odr constant [20 x i8] c"PQsendQueryPrepared\00"
@sparrow__postgres__pqsendqueryprepared_s2801304596.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqsendqueryprepared_s2801304596(i64 %p0, i64 %p1, i32 %p2, i64 %p3, i64 %p4, i64 %p5, i32 %p6) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqsendqueryprepared_s2801304596.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqsendqueryprepared_s2801304596.name, ptr @sparrow__postgres__pqsendqueryprepared_s2801304596.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i32 %p2, i64 %p3, i64 %p4, i64 %p5, i32 %p6)
  ret i32 %result
}

@sparrow__postgres__pqenterpipelinemode_s2296585664.name = linkonce_odr constant [20 x i8] c"PQenterPipelineMode\00"
@sparrow__postgres__pqenterpipelinemode_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqenterpipelinemode_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqenterpipelinemode_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqenterpipelinemode_s2296585664.name, ptr @sparrow__postgres__pqenterpipelinemode_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqpipelinesync_s2296585664.name = linkonce_odr constant [15 x i8] c"PQpipelineSync\00"
@sparrow__postgres__pqpipelinesync_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqpipelinesync_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqpipelinesync_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqpipelinesync_s2296585664.name, ptr @sparrow__postgres__pqpipelinesync_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqflush_s2296585664.name = linkonce_odr constant [8 x i8] c"PQflush\00"
@sparrow__postgres__pqflush_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqflush_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqflush_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqflush_s2296585664.name, ptr @sparrow__postgres__pqflush_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqntuples_s2296585664.name = linkonce_odr constant [10 x i8] c"PQntuples\00"
@sparrow__postgres__pqntuples_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqntuples_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqntuples_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqntuples_s2296585664.name, ptr @sparrow__postgres__pqntuples_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqnfields_s2296585664.name = linkonce_odr constant [10 x i8] c"PQnfields\00"
@sparrow__postgres__pqnfields_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqnfields_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqnfields_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqnfields_s2296585664.name, ptr @sparrow__postgres__pqnfields_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqfname_s3292390774.name = linkonce_odr constant [8 x i8] c"PQfname\00"
@sparrow__postgres__pqfname_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqfname_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqfname_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqfname_s3292390774.name, ptr @sparrow__postgres__pqfname_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

@sparrow__postgres__pqftype_s2986381035.name = linkonce_odr constant [8 x i8] c"PQftype\00"
@sparrow__postgres__pqftype_s2986381035.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqftype_s2986381035(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqftype_s2986381035.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqftype_s2986381035.name, ptr @sparrow__postgres__pqftype_s2986381035.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__postgres__pqgetisnull_s3011166630.name = linkonce_odr constant [12 x i8] c"PQgetisnull\00"
@sparrow__postgres__pqgetisnull_s3011166630.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqgetisnull_s3011166630(i64 %p0, i32 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqgetisnull_s3011166630.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqgetisnull_s3011166630.name, ptr @sparrow__postgres__pqgetisnull_s3011166630.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__postgres__pqgetlength_s3011166630.name = linkonce_odr constant [12 x i8] c"PQgetlength\00"
@sparrow__postgres__pqgetlength_s3011166630.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqgetlength_s3011166630(i64 %p0, i32 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqgetlength_s3011166630.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqgetlength_s3011166630.name, ptr @sparrow__postgres__pqgetlength_s3011166630.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__postgres__pqgetvalue_s3837083093.name = linkonce_odr constant [11 x i8] c"PQgetvalue\00"
@sparrow__postgres__pqgetvalue_s3837083093.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqgetvalue_s3837083093(i64 %p0, i32 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqgetvalue_s3837083093.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqgetvalue_s3837083093.name, ptr @sparrow__postgres__pqgetvalue_s3837083093.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1, i32 %p2)
  ret i64 %result
}

@sparrow__postgres__pqgetresult_s2657558939.name = linkonce_odr constant [12 x i8] c"PQgetResult\00"
@sparrow__postgres__pqgetresult_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__postgres__pqgetresult_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqgetresult_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqgetresult_s2657558939.name, ptr @sparrow__postgres__pqgetresult_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__postgres__pqexitpipelinemode_s2296585664.name = linkonce_odr constant [19 x i8] c"PQexitPipelineMode\00"
@sparrow__postgres__pqexitpipelinemode_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqexitpipelinemode_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqexitpipelinemode_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqexitpipelinemode_s2296585664.name, ptr @sparrow__postgres__pqexitpipelinemode_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__postgres__pqlibversion_s3548187960.name = linkonce_odr constant [13 x i8] c"PQlibVersion\00"
@sparrow__postgres__pqlibversion_s3548187960.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__postgres__pqlibversion_s3548187960() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__postgres__pqlibversion_s3548187960.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__postgres.dl, ptr @sparrow__postgres__pqlibversion_s3548187960.name, ptr @sparrow__postgres__pqlibversion_s3548187960.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target()
  ret i32 %result
}

; Exception identity globals
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__postgres__connection_error = linkonce_odr constant [34 x i8] c"SPARROW.POSTGRES.CONNECTION_ERROR\00"



; External Ada subprogram declarations
declare i8 @sparrow__os__has_variable_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr}, {ptr, ptr})
declare i32 @sparrow__os__processor_count_s2162345698()
declare {ptr, ptr} @sparrow__os__error_message_s4000210170(i32)
declare void @sparrow__os__write_error_s2428157781({ptr, ptr})
declare void @sparrow__os__quit_s2701081346(i32)
declare i8 @sparrow__os__exists_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_directory_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_file_s3862502820({ptr, ptr})
declare i64 @sparrow__os__size_s3864825756({ptr, ptr})
declare i64 @sparrow__os__modified_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__os__compose_s2676459095({ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__os__rename_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__os__delete_file_s2428157781({ptr, ptr})
declare void @sparrow__os__create_path_s2428157781({ptr, ptr})
declare {ptr, ptr} @sparrow__os__file_names_s2511072277({ptr, ptr})
declare i32 @sparrow__os__read_part_s4114207478({ptr, ptr}, i64, i64, i32)
declare void @sparrow__os__copy_file_s4156967407({ptr, ptr}, {ptr, ptr})
@sparrow__os__no_file = external global ptr
declare i32 @sparrow__os__create_file_s2476084859({ptr, ptr})
declare i8 @sparrow__os__is_open_s3577344920(ptr nonnull readonly dereferenceable(4))
declare void @sparrow__os__write_file_s4245399271(ptr nonnull readonly dereferenceable(4), {ptr, ptr})
declare void @sparrow__os__close_file_s2526518331(ptr nonnull dereferenceable(4))
declare i64 @sparrow__os__monotonic_s2385909576()
declare i64 @sparrow__os__unix_nanoseconds_s2187272380()
declare i64 @sparrow__os__unix_seconds_s2187272380()
declare i64 @sparrow__os__fetch_add_s2506649125(ptr, i64, i32, i32)
declare void @sparrow__os__add_s2912189042(ptr, i64, i32, i32)
declare void @sparrow__os__store_s2912189042(ptr, i64, i32, i32)
declare i64 @sparrow__os__load_s2570083880(ptr, i32, i32)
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

  ; [sparrow-postgres.ads:42:4]
  ; CONST Bool_Oid : i32
@sparrow__postgres__bool_oid = linkonce_odr constant i32 16
  ; [sparrow-postgres.ads:43:4]
  ; CONST Bytea_Oid : i32
@sparrow__postgres__bytea_oid = linkonce_odr constant i32 17
  ; [sparrow-postgres.ads:44:4]
  ; CONST Int8_Oid : i32
@sparrow__postgres__int8_oid = linkonce_odr constant i32 20
  ; [sparrow-postgres.ads:45:4]
  ; CONST Int2_Oid : i32
@sparrow__postgres__int2_oid = linkonce_odr constant i32 21
  ; [sparrow-postgres.ads:46:4]
  ; CONST Int4_Oid : i32
@sparrow__postgres__int4_oid = linkonce_odr constant i32 23
  ; [sparrow-postgres.ads:47:4]
  ; CONST Text_Oid : i32
@sparrow__postgres__text_oid = linkonce_odr constant i32 25
  ; [sparrow-postgres.ads:48:4]
  ; CONST Json_Oid : i32
@sparrow__postgres__json_oid = linkonce_odr constant i32 114
  ; [sparrow-postgres.ads:49:4]
  ; CONST Float4_Oid : i32
@sparrow__postgres__float4_oid = linkonce_odr constant i32 700
  ; [sparrow-postgres.ads:50:4]
  ; CONST Float8_Oid : i32
@sparrow__postgres__float8_oid = linkonce_odr constant i32 701
  ; [sparrow-postgres.ads:51:4]
  ; CONST Timestamptz_Oid : i32
@sparrow__postgres__timestamptz_oid = linkonce_odr constant i32 1184
  ; [sparrow-postgres.ads:52:4]
  ; CONST Bool_Array_Oid : i32
@sparrow__postgres__bool_array_oid = linkonce_odr constant i32 1000
  ; [sparrow-postgres.ads:53:4]
  ; CONST Int4_Array_Oid : i32
@sparrow__postgres__int4_array_oid = linkonce_odr constant i32 1007
  ; [sparrow-postgres.ads:54:4]
  ; CONST Text_Array_Oid : i32
@sparrow__postgres__text_array_oid = linkonce_odr constant i32 1009
  ; [sparrow-postgres.ads:55:4]
  ; CONST Int8_Array_Oid : i32
@sparrow__postgres__int8_array_oid = linkonce_odr constant i32 1016
  ; [sparrow-postgres.ads:59:4]
  ; CONST No_Parameters : ptr
@sparrow__postgres__no_parameters = global ptr null, align 4

; ============================================================
; FUNCTION Define
  ; [sparrow-postgres.ads:76:4]
; ============================================================
define ptr @sparrow__postgres__define_s3540504727({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %name_s12204 = alloca {ptr, ptr}
  %text_s12205 = alloca {ptr, ptr}
  %parameter_types_s12206 = alloca {ptr, ptr}
  %t81 = alloca i32  ; disc for aggregate
  %t82 = alloca i32  ; disc for aggregate
  %t83 = alloca i32  ; disc for aggregate
  store {ptr, ptr} %p0, ptr %name_s12204
  store {ptr, ptr} %p1, ptr %text_s12205
  store {ptr, ptr} %p2, ptr %parameter_types_s12206
  ; [sparrow-postgres.ads:77:6]
  ; RETURN from Define
  %t6 = load {ptr, ptr}, ptr %name_s12204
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
  %t19 = load {ptr, ptr}, ptr %text_s12205
  %a.bounds.20 = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %t25 = sext i32 %a1.first.22 to i64
  %t26 = sext i32 %a1.last.24 to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t32 = load {ptr, ptr}, ptr %parameter_types_s12206
  %a.bounds.33 = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first.35 = load i32, ptr %a1.first.addr.34
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = sext i32 %a1.first.35 to i64
  %t39 = sext i32 %a1.last.37 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t46 = add i64 0, 4
  %t48 = add i64 %t46, 4
  %t50 = add i64 %t48, 4
  %t53 = sext i64 1 to i128
  %t54 = sext i64 %t17 to i128
  %t55 = sub i128 %t54, %t53
  %t56 = add i128 %t55, 1
  %t57 = icmp sgt i128 %t53, %t54
  %t58 = select i1 %t57, i128 0, i128 %t56
  %t59 = trunc i128 %t58 to i64
  %t60 = mul i64 1, %t59
  %t61 = add i64 %t50, %t60
  %t64 = sext i64 1 to i128
  %t65 = sext i64 %t30 to i128
  %t66 = sub i128 %t65, %t64
  %t67 = add i128 %t66, 1
  %t68 = icmp sgt i128 %t64, %t65
  %t69 = select i1 %t68, i128 0, i128 %t67
  %t70 = trunc i128 %t69 to i64
  %t71 = mul i64 1, %t70
  %t72 = add i64 %t61, %t71
  %t74 = add i64 %t72, 262140
  %stack.now.75 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.76 = ptrtoint ptr %stack.now.75 to i64
  %frame.reaches = sub i64 %stack.now.addr.76, %t74  ; where this frame reaches
  %stack.floor.78 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.79 = icmp ugt i64 %frame.reaches, %stack.floor.78
  br i1 %stack.fits.79, label %L4, label %L3, !prof !1  ; stack extent probe
L3:
  call void @__ada_stack_check(i64 %t74)  ; storage exhaustion check
  br label %L4
L4:
  %t80 = alloca i8, i64 %t74, align 16  ; record aggregate (run-time size)
  call void asm sideeffect "", "r"(ptr %t80)
  %t84 = getelementptr i8, ptr %t80, i64 0  ; field
  %t86 = load {ptr, ptr}, ptr %name_s12204
  %a.bounds.87 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %t92 = sext i32 %a1.first.89 to i64
  %t93 = sext i32 %a1.last.91 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = trunc i64 %t97 to i32
  %t101 = icmp sge i32 %t98, 1
  %t102 = icmp sle i32 %t98, 2147483647
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L6, label %L5, !prof !1
L5:
  br label %L7
L7:
  %t104 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t104)  ; bound check
  unreachable
L6:
  store i32 %t98, ptr %t84
  %t105 = trunc i64 %t97 to i32
  store i32 %t105, ptr %t81
  %t106 = getelementptr i8, ptr %t80, i64 4  ; field
  %t108 = load {ptr, ptr}, ptr %text_s12205
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t120 = trunc i64 %t119 to i32
  %t123 = icmp sge i32 %t120, 1
  %t124 = icmp sle i32 %t120, 2147483647
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L9, label %L8, !prof !1
L8:
  br label %L7  ; bound check
L9:
  store i32 %t120, ptr %t106
  %t126 = trunc i64 %t119 to i32
  store i32 %t126, ptr %t82
  %t127 = getelementptr i8, ptr %t80, i64 8  ; field
  %t129 = load {ptr, ptr}, ptr %parameter_types_s12206
  %a.bounds.130 = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.130, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t135 = sext i32 %a1.first.132 to i64
  %t136 = sext i32 %a1.last.134 to i64
  %t137 = sub i64 %t136, %t135
  %t138 = add i64 %t137, 1
  %t139 = icmp sgt i64 %t135, %t136
  %t140 = select i1 %t139, i64 0, i64 %t138
  %t141 = trunc i64 %t140 to i32
  %t144 = icmp sge i32 %t141, 0
  %t145 = icmp sle i32 %t141, 65535
  %t146 = and i1 %t144, %t145
  br i1 %t146, label %L11, label %L10, !prof !1
L10:
  br label %L7  ; bound check
L11:
  store i32 %t141, ptr %t127
  %t147 = trunc i64 %t140 to i32
  store i32 %t147, ptr %t83
  %t148 = getelementptr i8, ptr %t80, i64 12  ; field
  %t149 = getelementptr i8, ptr %t80, i64 0
  %t150 = load i32, ptr %t149  ; instance discriminant
  %t151 = sext i32 %t150 to i64
  %t152 = getelementptr i8, ptr %t80, i64 4
  %t153 = load i32, ptr %t152  ; instance discriminant
  %t154 = sext i32 %t153 to i64
  %t155 = getelementptr i8, ptr %t80, i64 8
  %t156 = load i32, ptr %t155  ; instance discriminant
  %t157 = sext i32 %t156 to i64
  %t160 = sext i64 1 to i128
  %t161 = sext i64 %t151 to i128
  %t162 = sub i128 %t161, %t160
  %t163 = add i128 %t162, 1
  %t164 = icmp sgt i128 %t160, %t161
  %t165 = select i1 %t164, i128 0, i128 %t163
  %t166 = trunc i128 %t165 to i64
  %t167 = mul i64 1, %t166
  %t168 = load {ptr, ptr}, ptr %name_s12204
  %t170 = load i32, ptr %t81
  %t173 = icmp sle i32 1, %t170
  %t174 = icmp slt i32 1, 1
  %t175 = icmp sgt i32 %t170, 2147483647
  %t176 = or i1 %t174, %t175  ; component bounds vs index subtype
  %t177 = and i1 %t173, %t176
  br i1 %t177, label %L12, label %L13, !prof !0
L12:
  br label %L7  ; aggregate component bounds exceed the component index subtype
L13:
  %a.bounds.178 = extractvalue {ptr, ptr} %t168, 1
  %a1.first.addr.179 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  %a1.first.180 = load i32, ptr %a1.first.addr.179
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %t183 = icmp ne i32 %a1.first.180, 1
  %t184 = icmp ne i32 %a1.last.182, %t170
  %t185 = or i1 %t183, %t184
  br i1 %t185, label %L14, label %L15, !prof !0
L14:
  br label %L7  ; aggregate component bounds do not equal component subtype
L15:
  %a.data = extractvalue {ptr, ptr} %t168, 0
  %a.bounds.187 = extractvalue {ptr, ptr} %t168, 1
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.187, i32 0
  %a1.first.189 = load i32, ptr %a1.first.addr.188
  %a1.last.addr.190 = getelementptr inbounds i32, ptr %a.bounds.187, i32 1
  %a1.last.191 = load i32, ptr %a1.last.addr.190
  %t192 = sext i32 %a1.first.189 to i64
  %t193 = sext i32 %a1.last.191 to i64
  %t194 = sub i64 %t193, %t192
  %t195 = add i64 %t194, 1
  %t196 = icmp sgt i64 %t192, %t193
  %t197 = select i1 %t196, i64 0, i64 %t195
  %t198 = icmp slt i64 %t197, 0
  %t199 = select i1 %t198, i64 0, i64 %t197
  call void @llvm.memmove.p0.p0.i64(ptr %t148, ptr %a.data, i64 %t199, i1 false)
  %t200 = getelementptr i8, ptr %t80, i64 0
  %t201 = load i32, ptr %t200  ; instance discriminant
  %t202 = sext i32 %t201 to i64
  %t203 = getelementptr i8, ptr %t80, i64 4
  %t204 = load i32, ptr %t203  ; instance discriminant
  %t205 = sext i32 %t204 to i64
  %t206 = getelementptr i8, ptr %t80, i64 8
  %t207 = load i32, ptr %t206  ; instance discriminant
  %t208 = sext i32 %t207 to i64
  %t211 = add i64 0, 4
  %t213 = add i64 %t211, 4
  %t215 = add i64 %t213, 4
  %t218 = sext i64 1 to i128
  %t219 = sext i64 %t202 to i128
  %t220 = sub i128 %t219, %t218
  %t221 = add i128 %t220, 1
  %t222 = icmp sgt i128 %t218, %t219
  %t223 = select i1 %t222, i128 0, i128 %t221
  %t224 = trunc i128 %t223 to i64
  %t225 = mul i64 1, %t224
  %t226 = add i64 %t215, %t225
  %t227 = getelementptr i8, ptr %t80, i64 %t226  ; placed field
  %t228 = getelementptr i8, ptr %t80, i64 0
  %t229 = load i32, ptr %t228  ; instance discriminant
  %t230 = sext i32 %t229 to i64
  %t231 = getelementptr i8, ptr %t80, i64 4
  %t232 = load i32, ptr %t231  ; instance discriminant
  %t233 = sext i32 %t232 to i64
  %t234 = getelementptr i8, ptr %t80, i64 8
  %t235 = load i32, ptr %t234  ; instance discriminant
  %t236 = sext i32 %t235 to i64
  %t239 = sext i64 1 to i128
  %t240 = sext i64 %t233 to i128
  %t241 = sub i128 %t240, %t239
  %t242 = add i128 %t241, 1
  %t243 = icmp sgt i128 %t239, %t240
  %t244 = select i1 %t243, i128 0, i128 %t242
  %t245 = trunc i128 %t244 to i64
  %t246 = mul i64 1, %t245
  %t247 = load {ptr, ptr}, ptr %text_s12205
  %t249 = load i32, ptr %t82
  %t252 = icmp sle i32 1, %t249
  %t253 = icmp slt i32 1, 1
  %t254 = icmp sgt i32 %t249, 2147483647
  %t255 = or i1 %t253, %t254  ; component bounds vs index subtype
  %t256 = and i1 %t252, %t255
  br i1 %t256, label %L16, label %L17, !prof !0
L16:
  br label %L7  ; aggregate component bounds exceed the component index subtype
L17:
  %a.bounds.257 = extractvalue {ptr, ptr} %t247, 1
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.257, i32 0
  %a1.first.259 = load i32, ptr %a1.first.addr.258
  %a1.last.addr.260 = getelementptr inbounds i32, ptr %a.bounds.257, i32 1
  %a1.last.261 = load i32, ptr %a1.last.addr.260
  %t262 = icmp ne i32 %a1.first.259, 1
  %t263 = icmp ne i32 %a1.last.261, %t249
  %t264 = or i1 %t262, %t263
  br i1 %t264, label %L18, label %L19, !prof !0
L18:
  br label %L7  ; aggregate component bounds do not equal component subtype
L19:
  %a.data.265 = extractvalue {ptr, ptr} %t247, 0
  %a.bounds.266 = extractvalue {ptr, ptr} %t247, 1
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.268 = load i32, ptr %a1.first.addr.267
  %a1.last.addr.269 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.270 = load i32, ptr %a1.last.addr.269
  %t271 = sext i32 %a1.first.268 to i64
  %t272 = sext i32 %a1.last.270 to i64
  %t273 = sub i64 %t272, %t271
  %t274 = add i64 %t273, 1
  %t275 = icmp sgt i64 %t271, %t272
  %t276 = select i1 %t275, i64 0, i64 %t274
  %t277 = icmp slt i64 %t276, 0
  %t278 = select i1 %t277, i64 0, i64 %t276
  call void @llvm.memmove.p0.p0.i64(ptr %t227, ptr %a.data.265, i64 %t278, i1 false)
  %t279 = getelementptr i8, ptr %t80, i64 0
  %t280 = load i32, ptr %t279  ; instance discriminant
  %t281 = sext i32 %t280 to i64
  %t282 = getelementptr i8, ptr %t80, i64 4
  %t283 = load i32, ptr %t282  ; instance discriminant
  %t284 = sext i32 %t283 to i64
  %t285 = getelementptr i8, ptr %t80, i64 8
  %t286 = load i32, ptr %t285  ; instance discriminant
  %t287 = sext i32 %t286 to i64
  %t290 = add i64 0, 4
  %t292 = add i64 %t290, 4
  %t294 = add i64 %t292, 4
  %t297 = sext i64 1 to i128
  %t298 = sext i64 %t281 to i128
  %t299 = sub i128 %t298, %t297
  %t300 = add i128 %t299, 1
  %t301 = icmp sgt i128 %t297, %t298
  %t302 = select i1 %t301, i128 0, i128 %t300
  %t303 = trunc i128 %t302 to i64
  %t304 = mul i64 1, %t303
  %t305 = add i64 %t294, %t304
  %t308 = sext i64 1 to i128
  %t309 = sext i64 %t284 to i128
  %t310 = sub i128 %t309, %t308
  %t311 = add i128 %t310, 1
  %t312 = icmp sgt i128 %t308, %t309
  %t313 = select i1 %t312, i128 0, i128 %t311
  %t314 = trunc i128 %t313 to i64
  %t315 = mul i64 1, %t314
  %t316 = add i64 %t305, %t315
  %t317 = getelementptr i8, ptr %t80, i64 %t316  ; placed field
  %t318 = load {ptr, ptr}, ptr %parameter_types_s12206
  %t320 = load i32, ptr %t83
  %t323 = icmp sle i32 1, %t320
  %t324 = icmp slt i32 1, 1
  %t325 = icmp sgt i32 %t320, 2147483647
  %t326 = or i1 %t324, %t325  ; component bounds vs index subtype
  %t327 = and i1 %t323, %t326
  br i1 %t327, label %L20, label %L21, !prof !0
L20:
  br label %L7  ; aggregate component bounds exceed the component index subtype
L21:
  %a.bounds.328 = extractvalue {ptr, ptr} %t318, 1
  %a1.first.addr.329 = getelementptr inbounds i32, ptr %a.bounds.328, i32 0
  %a1.first.330 = load i32, ptr %a1.first.addr.329
  %a1.last.addr.331 = getelementptr inbounds i32, ptr %a.bounds.328, i32 1
  %a1.last.332 = load i32, ptr %a1.last.addr.331
  %t333 = icmp ne i32 %a1.first.330, 1
  %t334 = icmp ne i32 %a1.last.332, %t320
  %t335 = or i1 %t333, %t334
  br i1 %t335, label %L22, label %L23, !prof !0
L22:
  br label %L7  ; aggregate component bounds do not equal component subtype
L23:
  %a.data.336 = extractvalue {ptr, ptr} %t318, 0
  %a.bounds.337 = extractvalue {ptr, ptr} %t318, 1
  %a1.first.addr.338 = getelementptr inbounds i32, ptr %a.bounds.337, i32 0
  %a1.first.339 = load i32, ptr %a1.first.addr.338
  %a1.last.addr.340 = getelementptr inbounds i32, ptr %a.bounds.337, i32 1
  %a1.last.341 = load i32, ptr %a1.last.addr.340
  %t342 = sext i32 %a1.first.339 to i64
  %t343 = sext i32 %a1.last.341 to i64
  %t344 = sub i64 %t343, %t342
  %t345 = add i64 %t344, 1
  %t346 = icmp sgt i64 %t342, %t343
  %t347 = select i1 %t346, i64 0, i64 %t345
  %t348 = icmp slt i64 %t347, 0
  %t349 = select i1 %t348, i64 0, i64 %t347
  %t350 = mul i64 %t349, 4  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t317, ptr %a.data.336, i64 %t350, i1 false)
  %t352 = load i32, ptr %t81
  %t353 = icmp sgt i32 1, %t352
  br i1 %t353, label %L24, label %L25
L25:
  %t356 = icmp sge i32 1, 1
  %t357 = icmp sle i32 1, 2147483647
  %t358 = and i1 %t356, %t357
  br i1 %t358, label %L27, label %L26, !prof !1
L26:
  br label %L7  ; bound check
L27:
  %t361 = icmp sge i32 %t352, 1
  %t362 = icmp sle i32 %t352, 2147483647
  %t363 = and i1 %t361, %t362
  br i1 %t363, label %L29, label %L28, !prof !1
L28:
  br label %L7  ; bound check
L29:
  br label %L24
L24:
  %t365 = load i32, ptr %t82
  %t366 = icmp sgt i32 1, %t365
  br i1 %t366, label %L30, label %L31
L31:
  %t369 = icmp sge i32 1, 1
  %t370 = icmp sle i32 1, 2147483647
  %t371 = and i1 %t369, %t370
  br i1 %t371, label %L33, label %L32, !prof !1
L32:
  br label %L7  ; bound check
L33:
  %t374 = icmp sge i32 %t365, 1
  %t375 = icmp sle i32 %t365, 2147483647
  %t376 = and i1 %t374, %t375
  br i1 %t376, label %L35, label %L34, !prof !1
L34:
  br label %L7  ; bound check
L35:
  br label %L30
L30:
  %t378 = load i32, ptr %t83
  %t379 = icmp sgt i32 1, %t378
  br i1 %t379, label %L36, label %L37
L37:
  %t382 = icmp sge i32 1, 1
  %t383 = icmp sle i32 1, 2147483647
  %t384 = and i1 %t382, %t383
  br i1 %t384, label %L39, label %L38, !prof !1
L38:
  br label %L7  ; bound check
L39:
  %t387 = icmp sge i32 %t378, 1
  %t388 = icmp sle i32 %t378, 2147483647
  %t389 = and i1 %t387, %t388
  br i1 %t389, label %L41, label %L40, !prof !1
L40:
  br label %L7  ; bound check
L41:
  br label %L36
L36:
  %t390 = getelementptr i8, ptr %t80, i64 0
  %t391 = load i32, ptr %t390  ; instance discriminant
  %t392 = sext i32 %t391 to i64
  %t393 = getelementptr i8, ptr %t80, i64 4
  %t394 = load i32, ptr %t393  ; instance discriminant
  %t395 = sext i32 %t394 to i64
  %t396 = getelementptr i8, ptr %t80, i64 8
  %t397 = load i32, ptr %t396  ; instance discriminant
  %t398 = sext i32 %t397 to i64
  %t401 = add i64 0, 4
  %t403 = add i64 %t401, 4
  %t405 = add i64 %t403, 4
  %t408 = sext i64 1 to i128
  %t409 = sext i64 %t392 to i128
  %t410 = sub i128 %t409, %t408
  %t411 = add i128 %t410, 1
  %t412 = icmp sgt i128 %t408, %t409
  %t413 = select i1 %t412, i128 0, i128 %t411
  %t414 = trunc i128 %t413 to i64
  %t415 = mul i64 1, %t414
  %t416 = add i64 %t405, %t415
  %t419 = sext i64 1 to i128
  %t420 = sext i64 %t395 to i128
  %t421 = sub i128 %t420, %t419
  %t422 = add i128 %t421, 1
  %t423 = icmp sgt i128 %t419, %t420
  %t424 = select i1 %t423, i128 0, i128 %t422
  %t425 = trunc i128 %t424 to i64
  %t426 = mul i64 1, %t425
  %t427 = add i64 %t416, %t426
  %t429 = add i64 %t427, 262140
  %t430 = call ptr @__ada_sec_stack_alloc(i64 %t429)
  call void @llvm.memcpy.p0.p0.i64(ptr %t430, ptr %t80, i64 %t429, i1 false)  ; record return copy
  ret ptr %t430
}

  ; [sparrow-postgres.ads:88:4]
  ; CONST No_State : ptr
@sparrow__postgres__no_state = global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:89:4]
  ; CONST Unique_Violation : ptr
@sparrow__postgres__unique_violation = global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:90:4]
  ; CONST Foreign_Key_Violation : ptr
@sparrow__postgres__foreign_key_violation = global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:91:4]
  ; CONST Not_Null_Violation : ptr
@sparrow__postgres__not_null_violation = global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:92:4]
  ; CONST Check_Violation : ptr
@sparrow__postgres__check_violation = global [5 x i8] zeroinitializer, align 4
  ; [sparrow-postgres.ads:93:4]
  ; CONST Serialization_Failure : ptr
@sparrow__postgres__serialization_failure = global [5 x i8] zeroinitializer, align 4

; ============================================================
; FUNCTION Is_Null
  ; [sparrow-postgres.ads:229:4]
; ============================================================
define i8 @sparrow__postgres__is_null_s2207201480(ptr nonnull readonly dereferenceable(8) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L43, label %L42, !prof !1  ; stack extent probe
L42:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L43
L43:
  %item_s12270 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.ads:229:77]
  ; RETURN from Is_Null
  ; apply Is_Null (function)
  ; apply Field (type conversion)
  %t6 = call i8 @sparrow__postgres_wire__is_null_s2489831448(ptr %item_s12270)
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t6
}


; ============================================================
; FUNCTION Valid
  ; [sparrow-postgres.ads:255:4]
; ============================================================
define i8 @sparrow__postgres__valid_s2166706520(ptr nonnull readonly dereferenceable(643) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L45, label %L44, !prof !1  ; stack extent probe
L44:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L45
L45:
  %this_s12275 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.ads:259:7]
  ; RETURN from Valid
  ; apply Valid (function)
  %t6 = getelementptr i8, ptr %this_s12275, i64 8  ; field
  %t7 = call i8 @sparrow__buffers__valid_s2718500060(ptr %t6)
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check48
Landthen_check48:
  br i1 %t8, label %Landthen_right46, label %Landthen_done47
Landthen_right46:
  ; apply Valid (function)
  %t10 = getelementptr i8, ptr %this_s12275, i64 29  ; field
  %t11 = call i8 @sparrow__buffers__valid_s2718500060(ptr %t10)
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_merge49
Landthen_merge49:
  br label %Landthen_done47
Landthen_done47:
  %t13 = phi i1 [ false, %Landthen_check48 ], [ %t12, %Landthen_merge49 ]
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br label %Landthen_check52
Landthen_check52:
  br i1 %t15, label %Landthen_right50, label %Landthen_done51
Landthen_right50:
  ; apply Valid (function)
  %t17 = getelementptr i8, ptr %this_s12275, i64 622  ; field
  %t18 = call i8 @sparrow__buffers__valid_s2718500060(ptr %t17)
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge53
Landthen_merge53:
  br label %Landthen_done51
Landthen_done51:
  %t20 = phi i1 [ false, %Landthen_check52 ], [ %t19, %Landthen_merge53 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check56
Landthen_check56:
  br i1 %t22, label %Landthen_right54, label %Landthen_done55
Landthen_right54:
  ; [sparrow-postgres.ads:257:17]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t24 = getelementptr i8, ptr %this_s12275, i64 50  ; field
  %t25 = load {ptr, ptr}, ptr %t24  ; .Fields
  %t26 = inttoptr i64 0 to ptr
  %t28 = extractvalue {ptr, ptr} %t25, 0
  %t27 = icmp eq ptr %t28, %t26
  %t29 = zext i1 %t27 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L58, label %L59  ; IF expression condition
L58:
  %t32 = getelementptr i8, ptr %this_s12275, i64 66  ; field
  %t33 = load i32, ptr %t32  ; .Field_Count
  %t34 = add i32 0, 0
  %t35 = icmp eq i32 %t33, %t34
  %t36 = zext i1 %t35 to i8
  br label %L60
L60:
  br label %L57
L59:
  %t39 = getelementptr i8, ptr %this_s12275, i64 50  ; field
  %t40 = load {ptr, ptr}, ptr %t39  ; .Fields
  %a.data = extractvalue {ptr, ptr} %t40, 0
  %t42 = icmp eq ptr %a.data, null
  br i1 %t42, label %L61, label %L62, !prof !0
L61:
  br label %L63
L63:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t43)  ; access-to-object attribute prefix is null
  unreachable
L62:
  %a.bounds = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t47 = add i32 0, 1
  %t48 = icmp eq i32 %a1.first, %t47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Landthen_check66
Landthen_check66:
  br i1 %t50, label %Landthen_right64, label %Landthen_done65
Landthen_right64:
  %t52 = getelementptr i8, ptr %this_s12275, i64 66  ; field
  %t53 = load i32, ptr %t52  ; .Field_Count
  %t56 = getelementptr i8, ptr %this_s12275, i64 50  ; field
  %t57 = load {ptr, ptr}, ptr %t56  ; .Fields
  %a.data.58 = extractvalue {ptr, ptr} %t57, 0
  %t59 = icmp eq ptr %a.data.58, null
  br i1 %t59, label %L67, label %L68, !prof !0
L67:
  br label %L63  ; access-to-object attribute prefix is null
L68:
  %a.bounds.60 = extractvalue {ptr, ptr} %t57, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t63 = icmp sle i32 %t53, %a1.last
  %t64 = zext i1 %t63 to i8
  %t65 = icmp ne i8 %t64, 0
  br label %Landthen_merge69
Landthen_merge69:
  br label %Landthen_done65
Landthen_done65:
  %t66 = phi i1 [ false, %Landthen_check66 ], [ %t65, %Landthen_merge69 ]
  %t67 = zext i1 %t66 to i8
  br label %L70
L70:
  br label %L57
L57:
  %t68 = phi i8 [ %t36, %L60 ], [ %t67, %L70 ]
  %t69 = icmp ne i8 %t68, 0
  br label %Landthen_merge71
Landthen_merge71:
  br label %Landthen_done55
Landthen_done55:
  %t70 = phi i1 [ false, %Landthen_check56 ], [ %t69, %Landthen_merge71 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Landthen_check74
Landthen_check74:
  br i1 %t72, label %Landthen_right72, label %Landthen_done73
Landthen_right72:
  ; [sparrow-postgres.ads:259:17]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t74 = getelementptr i8, ptr %this_s12275, i64 78  ; field
  %t75 = load {ptr, ptr}, ptr %t74  ; .Bound_Types
  %t76 = inttoptr i64 0 to ptr
  %t78 = extractvalue {ptr, ptr} %t75, 0
  %t77 = icmp eq ptr %t78, %t76
  %t79 = zext i1 %t77 to i8
  %t80 = icmp ne i8 %t79, 0
  br i1 %t80, label %L76, label %L77  ; IF expression condition
L76:
  %t82 = getelementptr i8, ptr %this_s12275, i64 94  ; field
  %t83 = load i32, ptr %t82  ; .Bound_Count
  %t84 = add i32 0, 0
  %t85 = icmp eq i32 %t83, %t84
  %t86 = zext i1 %t85 to i8
  br label %L78
L78:
  br label %L75
L77:
  %t89 = getelementptr i8, ptr %this_s12275, i64 78  ; field
  %t90 = load {ptr, ptr}, ptr %t89  ; .Bound_Types
  %a.data.91 = extractvalue {ptr, ptr} %t90, 0
  %t92 = icmp eq ptr %a.data.91, null
  br i1 %t92, label %L79, label %L80, !prof !0
L79:
  br label %L63  ; access-to-object attribute prefix is null
L80:
  %a.bounds.93 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %t96 = add i32 0, 1
  %t97 = icmp eq i32 %a1.first.95, %t96
  %t98 = zext i1 %t97 to i8
  %t99 = icmp ne i8 %t98, 0
  br label %Landthen_check83
Landthen_check83:
  br i1 %t99, label %Landthen_right81, label %Landthen_done82
Landthen_right81:
  %t101 = getelementptr i8, ptr %this_s12275, i64 94  ; field
  %t102 = load i32, ptr %t101  ; .Bound_Count
  %t105 = getelementptr i8, ptr %this_s12275, i64 78  ; field
  %t106 = load {ptr, ptr}, ptr %t105  ; .Bound_Types
  %a.data.107 = extractvalue {ptr, ptr} %t106, 0
  %t108 = icmp eq ptr %a.data.107, null
  br i1 %t108, label %L84, label %L85, !prof !0
L84:
  br label %L63  ; access-to-object attribute prefix is null
L85:
  %a.bounds.109 = extractvalue {ptr, ptr} %t106, 1
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %t112 = icmp sle i32 %t102, %a1.last.111
  %t113 = zext i1 %t112 to i8
  %t114 = icmp ne i8 %t113, 0
  br label %Landthen_merge86
Landthen_merge86:
  br label %Landthen_done82
Landthen_done82:
  %t115 = phi i1 [ false, %Landthen_check83 ], [ %t114, %Landthen_merge86 ]
  %t116 = zext i1 %t115 to i8
  br label %L87
L87:
  br label %L75
L75:
  %t117 = phi i8 [ %t86, %L78 ], [ %t116, %L87 ]
  %t118 = icmp ne i8 %t117, 0
  br label %Landthen_merge88
Landthen_merge88:
  br label %Landthen_done73
Landthen_done73:
  %t119 = phi i1 [ false, %Landthen_check74 ], [ %t118, %Landthen_merge88 ]
  %t120 = zext i1 %t119 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t120
}


; ============================================================
; FUNCTION Is_Connected
  ; [sparrow-postgres.ads:263:4]
; ============================================================
define i8 @sparrow__postgres__is_connected_s2166706520(ptr nonnull readonly dereferenceable(643) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12278 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.ads:263:77]
  ; RETURN from Is_Connected
  %t6 = getelementptr i8, ptr %this_s12278, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}

  ; [sparrow-postgres.adb:21:4]
  ; CONST Max_Fields : i32
  ; [sparrow-postgres.adb:24:4]
  ; CONST Postgres_Epoch : i32
  ; [sparrow-postgres.adb:26:4]
  ; CONST Execute_Command : i8
@sparrow__postgres__execute_command = global i8 0, align 2
  ; [sparrow-postgres.adb:27:4]
  ; CONST Sync_Command : i8
@sparrow__postgres__sync_command = global i8 0, align 2
  ; [sparrow-postgres.adb:88:4]
  ; CONST CONNECTION_OK : i32
  ; [sparrow-postgres.adb:89:4]
  ; CONST PGRES_EMPTY_QUERY : i32
  ; [sparrow-postgres.adb:90:4]
  ; CONST PGRES_COMMAND_OK : i32
  ; [sparrow-postgres.adb:91:4]
  ; CONST PGRES_TUPLES_OK : i32
  ; [sparrow-postgres.adb:92:4]
  ; CONST PGRES_FATAL_ERROR : i32
  ; [sparrow-postgres.adb:93:4]
  ; CONST PGRES_PIPELINE_SYNC : i32
  ; [sparrow-postgres.adb:94:4]
  ; CONST PG_DIAG_SQLSTATE : i32
  ; [sparrow-postgres.adb:95:4]
  ; CONST PG_DIAG_MESSAGE : i32
  ; [sparrow-postgres.adb:96:4]
  ; CONST Binary_Format : i32

; ============================================================
; FUNCTION To_Ada
  ; [sparrow-postgres.adb:99:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %p0) inlinehint {
entry:
  %item_s12367 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L92, label %L91, !prof !1  ; stack extent probe
L91:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L92
L92:
  store i64 %p0, ptr %item_s12367
  ; [sparrow-postgres.adb:99:66]
  ; RETURN from To_Ada
  ; apply From_C (function)
  %t5 = load i64, ptr %item_s12367
  %t6 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t5)
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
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
  %t19 = mul i64 %t18, 1
  %a.block.bytes = add i64 %t19, 8  ; bounds and elements together
  %a.bounds.21 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.22 = getelementptr i8, ptr %a.bounds.21, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.21, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.22, ptr %a.data, i64 %t19, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.22, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.21, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Clip
  ; [sparrow-postgres.adb:103:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %text_s12369 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12369
  ; [sparrow-postgres.adb:104:7]
  ; RETURN from Clip
  ; [sparrow-postgres.adb:104:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %text_s12369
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
  %t18 = add i32 0, 512
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sle i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L96, label %L97  ; IF expression condition
L96:
  %t23 = load {ptr, ptr}, ptr %text_s12369
  br label %L98
L98:
  br label %L95
L97:
  %t24 = getelementptr [3 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  ; apply Text (symbol)
  %t27 = load {ptr, ptr}, ptr %text_s12369
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t35 = load {ptr, ptr}, ptr %text_s12369
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = add i32 0, 508
  %t41 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.38, i32 %t39)
  %t42 = extractvalue {i32, i1} %t41, 0
  %t43 = extractvalue {i32, i1} %t41, 1
  br i1 %t43, label %L99, label %L100, !prof !0
L99:
  br label %L101
L101:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; arithmetic overflow
  unreachable
L100:
  %t46 = load {ptr, ptr}, ptr %text_s12369
  %a.bounds.47 = extractvalue {ptr, ptr} %t46, 1
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = icmp slt i32 %t42, %a1.first.31
  %t51 = icmp sgt i32 %t42, %a1.last.33
  %t52 = or i1 %t50, %t51
  %t53 = icmp slt i32 %a1.last.49, %a1.first.31
  %t54 = or i1 %t52, %t53
  %t55 = icmp sgt i32 %a1.last.49, %a1.last.33
  %t56 = or i1 %t54, %t55
  %t57 = icmp sle i32 %t42, %a1.last.49
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L102, label %L103, !prof !0
L102:
  br label %L101  ; slice bound outside array
L103:
  %t59 = sub i32 %t42, %a1.first.31
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t59  ; &A (slice'FIRST)
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t42, ptr %a1.first.addr.62
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.49, ptr %a1.last.addr.63
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr %a.bounds.slot, 1
  %a.bounds.66 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %a.data.71 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %fat.65, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %a.data.77 = extractvalue {ptr, ptr} %fat.65, 0
  %t78 = sext i32 %a1.first.68 to i64
  %t79 = sext i32 %a1.last.70 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = sext i32 %a1.first.74 to i64
  %t85 = sext i32 %a1.last.76 to i64
  %t86 = sub i64 %t85, %t84
  %t87 = add i64 %t86, 1
  %t88 = icmp sgt i64 %t84, %t85
  %t89 = select i1 %t88, i64 0, i64 %t87
  %t90 = add i64 %t83, %t89
  %t91 = icmp eq i64 %t83, 0
  %t92 = select i1 %t91, i32 %a1.first.74, i32 %a1.first.68  ; result low (null-left → right's low)
  %t93 = sext i32 %t92 to i64
  %t94 = add i64 %t93, %t90
  %t95 = sub i64 %t94, 1  ; low + total_len - 1
  %t96 = sext i32 %a1.last.76 to i64
  %t97 = select i1 %t91, i64 %t96, i64 %t95  ; result high (null-left → right's high)
  %t98 = icmp ne i64 %t90, 0
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sgt i64 %t97, %t100
  %t102 = and i1 %t101, %t98  ; upper-bound check (non-null result)
  br i1 %t102, label %L104, label %L105, !prof !0
L104:
  br label %L101  ; catenation result upper bound exceeds index subtype
L105:
  %a.block.bytes = add i64 %t90, 8  ; bounds and elements together
  %a.bounds.104 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.105 = getelementptr i8, ptr %a.bounds.104, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.105, ptr %a.data.71, i64 %t83, i1 false)
  %t106 = getelementptr i8, ptr %a.data.105, i64 %t83
  call void @llvm.memcpy.p0.p0.i64(ptr %t106, ptr %a.data.77, i64 %t89, i1 false)
  %t107 = trunc i64 %t97 to i32
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  store i32 %t92, ptr %a1.first.addr.108
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  store i32 %t107, ptr %a1.last.addr.109
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %a.data.105, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr %a.bounds.104, 1
  br label %L106
L106:
  br label %L95
L95:
  %t112 = phi {ptr, ptr} [ %t23, %L98 ], [ %fat.111, %L106 ]
  %a.data.113 = extractvalue {ptr, ptr} %t112, 0
  %a.bounds.114 = extractvalue {ptr, ptr} %t112, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.114, i32 1
  %a1.last.118 = load i32, ptr %a1.last.addr.117
  %t119 = sext i32 %a1.first.116 to i64
  %t120 = sext i32 %a1.last.118 to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %t125 = mul i64 %t124, 1
  %a.block.bytes.126 = add i64 %t125, 8  ; bounds and elements together
  %a.bounds.127 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.126)
  %a.data.128 = getelementptr i8, ptr %a.bounds.127, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.127, ptr %a.bounds.114, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.128, ptr %a.data.113, i64 %t125, i1 false)
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %a.data.128, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr %a.bounds.127, 1
  ret {ptr, ptr} %fat.130
}


; ============================================================
; FUNCTION Trimmed
  ; [sparrow-postgres.adb:107:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %p0) {
entry:
  %text_s12371 = alloca {ptr, ptr}
  %last_s12372 = alloca i32
  %t43 = alloca i1  ; membership choices
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12371
  ; [sparrow-postgres.adb:108:7]
  ; VAR Last : i32
  %t6 = load {ptr, ptr}, ptr %text_s12371
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12372
  ; [sparrow-postgres.adb:110:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L109
  ; -- loop header (L109)
L109:
  ; -- WHILE condition
  %t11 = load i32, ptr %last_s12372, !range !7
  %t13 = load {ptr, ptr}, ptr %text_s12371
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.14, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t17 = icmp sge i32 %t11, %a1.first
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_check114
Landthen_check114:
  br i1 %t19, label %Landthen_right112, label %Landthen_done113
Landthen_right112:
  ; apply Text (symbol)
  %t20 = load {ptr, ptr}, ptr %text_s12371
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds.22 = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr.23 = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first.24 = load i32, ptr %a1.first.addr.23
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %t27 = load i32, ptr %last_s12372, !range !7
  %a.last = sext i32 %t27 to i64
  %t29 = sext i32 %a1.first.24 to i64
  %t30 = sext i32 %a1.last.26 to i64
  %index.offset = sub i64 %a.last, %t29  ; index - first
  %t32 = sub i64 %t30, %t29
  %t33 = add i64 %t32, 1
  %t34 = icmp slt i64 %t33, 1
  %index.room = select i1 %t34, i64 0, i64 %t33  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L115, label %L116, !prof !0
L115:
  br label %L117
L117:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; index check failed
  unreachable
L116:
  %t38 = sext i32 %t27 to i64
  %t39 = sext i32 %a1.first.24 to i64
  %elt.offset = sub nsw i64 %t38, %t39  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t43
  %t45 = icmp eq i8 %a.elt, 10
  %t46 = xor i1 %t45, 1
  %t47 = load i1, ptr %t43
  %t48 = and i1 %t47, %t46
  store i1 %t48, ptr %t43
  %t49 = load i1, ptr %t43
  br i1 %t49, label %L119, label %L118  ; try the next choice while none has matched
L119:
  %t51 = icmp eq i8 %a.elt, 13
  %t52 = xor i1 %t51, 1
  %t53 = load i1, ptr %t43
  %t54 = and i1 %t53, %t52
  store i1 %t54, ptr %t43
  %t55 = load i1, ptr %t43
  br i1 %t55, label %L120, label %L118  ; try the next choice while none has matched
L120:
  %t56 = add i8 0, 32
  %t57 = icmp eq i8 %a.elt, %t56
  %t58 = xor i1 %t57, 1
  %t59 = load i1, ptr %t43
  %t60 = and i1 %t59, %t58
  store i1 %t60, ptr %t43
  br label %L118
L118:
  %t61 = load i1, ptr %t43
  %t62 = xor i1 %t61, 1
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br label %Landthen_merge121
Landthen_merge121:
  br label %Landthen_done113
Landthen_done113:
  %t65 = phi i1 [ false, %Landthen_check114 ], [ %t64, %Landthen_merge121 ]
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L110, label %L111  ; WHILE cond -> body/exit
  ; -- loop body (L110)
L110:
  ; [sparrow-postgres.adb:111:10]
  ; ASSIGN Last :=
  %t68 = load i32, ptr %last_s12372, !range !7
  %t69 = add i32 0, 1
  %t71 = sub nsw i32 %t68, %t69  ; wrapping here is erroneous or impossible
  %t75 = icmp sge i32 %t71, 0
  %t76 = icmp sle i32 %t71, 2147483647
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L123, label %L122, !prof !1
L122:
  br label %L117  ; bound check
L123:
  store i32 %t71, ptr %last_s12372  ; assignment
  ; -- back to loop header
  br label %L109
  ; -- END LOOP (L111)
L111:
  ; [sparrow-postgres.adb:113:7]
  ; RETURN from Trimmed
  ; apply Text (symbol)
  %t78 = load {ptr, ptr}, ptr %text_s12371
  %a.data.79 = extractvalue {ptr, ptr} %t78, 0
  %a.bounds.80 = extractvalue {ptr, ptr} %t78, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t86 = load {ptr, ptr}, ptr %text_s12371
  %a.bounds.87 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %t90 = load i32, ptr %last_s12372, !range !7
  %t91 = icmp slt i32 %a1.first.89, %a1.first.82
  %t92 = icmp sgt i32 %a1.first.89, %a1.last.84
  %t93 = or i1 %t91, %t92
  %t94 = icmp slt i32 %t90, %a1.first.82
  %t95 = or i1 %t93, %t94
  %t96 = icmp sgt i32 %t90, %a1.last.84
  %t97 = or i1 %t95, %t96
  %t98 = icmp sle i32 %a1.first.89, %t90
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L124, label %L125, !prof !0
L124:
  br label %L117  ; slice bound outside array
L125:
  %t100 = sub i32 %a1.first.89, %a1.first.82
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.79, i32 %t100  ; &A (slice'FIRST)
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.89, ptr %a1.first.addr.103
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t90, ptr %a1.last.addr.104
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.107 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %fat, 1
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
; PROCEDURE Remember
  ; [sparrow-postgres.adb:116:4]
; ============================================================
define void @sparrow__postgres__remember_s2398935535(ptr nonnull noalias nocapture dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12375 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %kept_s12376 = alloca {ptr, ptr}
  %this_s12374 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12375
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:117:7]
  ; CONST Kept : {ptr, ptr}
  ; apply Clip (function)
  ; apply Trimmed (function)
  %t7 = load {ptr, ptr}, ptr %message_s12375
  %t8 = call {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %t7)
  %t9 = call {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %t8)
  store {ptr, ptr} %t9, ptr %kept_s12376  ; the object IS the result
  ; [sparrow-postgres.adb:119:7]
  ; ASSIGN indexed/slice :=
  %t11 = getelementptr i8, ptr %this_s12374, i64 106  ; field
  %t12 = add i32 0, 1
  %t14 = load {ptr, ptr}, ptr %kept_s12376
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = sext i32 %t12 to i64
  %t29 = icmp slt i64 %t26, 1
  %t30 = icmp sgt i64 %t26, 512
  %t31 = or i1 %t29, %t30
  %t32 = icmp slt i64 %t25, 1
  %t33 = or i1 %t31, %t32
  %t34 = icmp sgt i64 %t25, 512
  %t35 = or i1 %t33, %t34
  %t36 = icmp sle i64 %t26, %t25
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L128, label %L129, !prof !0
L128:
  br label %L130
L130:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; slice bound outside array
  unreachable
L129:
  %t39 = sub i64 %t26, 1  ; slice start - array low
  %t40 = sext i64 %t26 to i128
  %t41 = sext i64 %t25 to i128
  %t42 = sub i128 %t41, %t40
  %t43 = add i128 %t42, 1
  %t44 = icmp sgt i128 %t40, %t41
  %t45 = select i1 %t44, i128 0, i128 %t43
  %t46 = trunc i128 %t45 to i64
  %t47 = load {ptr, ptr}, ptr %kept_s12376
  %a.data = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.51 = extractvalue {ptr, ptr} %t47, 1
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
  %t62 = icmp ne i64 %t61, %t46
  br i1 %t62, label %L131, label %L132, !prof !0
L131:
  br label %L130  ; length check failed
L132:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %t11, i64 %t39  ; &A (component)
  %a.elt.addr.64 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.64, i64 %t46, i1 false)
  ; [sparrow-postgres.adb:120:7]
  ; ASSIGN .Reason_Length :=
  %t66 = getelementptr i8, ptr %this_s12374, i64 618  ; field
  %t68 = load {ptr, ptr}, ptr %kept_s12376
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t74 = sext i32 %a1.first.71 to i64
  %t75 = sext i32 %a1.last.73 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t82 = sext i32 0 to i64
  %t83 = sext i32 512 to i64
  %t84 = icmp sge i64 %t79, %t82
  %t85 = icmp sle i64 %t79, %t83
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L134, label %L133, !prof !1
L133:
  br label %L130  ; bound check
L134:
  %t87 = trunc i64 %t79 to i32
  store i32 %t87, ptr %t66  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-postgres.adb:124:4]
; ============================================================
define void @sparrow__postgres__fail_s2398935535(ptr nonnull noalias nocapture dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12379 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L136, label %L135, !prof !1  ; stack extent probe
L135:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L136
L136:
  %this_s12378 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12379
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:126:7]
  ; CALL Remember
  ; apply Remember (procedure)
  %t8 = load {ptr, ptr}, ptr %message_s12379
  call void @sparrow__postgres__remember_s2398935535(ptr %this_s12378, {ptr, ptr} %t8)
  ; [sparrow-postgres.adb:127:7]
  ; RAISE sparrow__postgres__connection_error
  ; apply To_String (function)
  ; apply Clip (function)
  ; apply Trimmed (function)
  %t9 = load {ptr, ptr}, ptr %message_s12379
  %t10 = call {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %t9)
  %t11 = call {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %t10)
  %t12 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t11)
  call void @__ada_pend_message({ptr, ptr} %t12)
  %t13 = ptrtoint ptr @__exc.sparrow__postgres__connection_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
}


; ============================================================
; PROCEDURE Fail_From_Library
  ; [sparrow-postgres.adb:131:4]
; ============================================================
define void @sparrow__postgres__fail_from_library_s2398935535(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %what_s12382 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L138, label %L137, !prof !1  ; stack extent probe
L137:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L138
L138:
  %this_s12381 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %what_s12382
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:132:7]
  ; CALL Fail
  ; apply Fail (procedure)
  %t8 = load {ptr, ptr}, ptr %what_s12382
  %t9 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  ; apply Trimmed (function)
  ; apply To_Ada (function)
  ; apply PQerrorMessage (function)
  %t13 = getelementptr i8, ptr %this_s12381, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  %t15 = call i64 @sparrow__postgres__pqerrormessage_s2657558939(i64 %t14)
  %t16 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t15)
  %t17 = call {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %t16)
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.data.35 = extractvalue {ptr, ptr} %t17, 0
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = sext i32 %a1.first.26 to i64
  %t43 = sext i32 %a1.last.28 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = add i64 %t41, %t47
  %t49 = sext i32 %a1.first.32 to i64
  %t50 = sext i32 %a1.last.34 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = add i64 %t48, %t54
  %t56 = icmp eq i64 %t41, 0
  %t57 = select i1 %t56, i32 %a1.first.26, i32 %a1.first  ; result low (null-left → right's low)
  %t58 = icmp eq i64 %t48, 0
  %t59 = select i1 %t58, i32 %a1.first.32, i32 %t57  ; result low (null-left → right's low)
  %t60 = sext i32 %t59 to i64
  %t61 = add i64 %t60, %t55
  %t62 = sub i64 %t61, 1  ; low + total_len - 1
  %t63 = sext i32 %a1.last.34 to i64
  %t64 = select i1 %t58, i64 %t63, i64 %t62  ; result high (null-left → right's high)
  %t65 = icmp ne i64 %t55, 0
  %t67 = sext i32 2147483647 to i64
  %t68 = icmp sgt i64 %t64, %t67
  %t69 = and i1 %t68, %t65  ; upper-bound check (non-null result)
  br i1 %t69, label %L139, label %L140, !prof !0
L139:
  br label %L141
L141:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t70)  ; catenation result upper bound exceeds index subtype
  unreachable
L140:
  %a.block.bytes = add i64 %t55, 8  ; bounds and elements together
  %a.bounds.72 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.73 = getelementptr i8, ptr %a.bounds.72, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.73, ptr %a.data, i64 %t41, i1 false)
  %t74 = getelementptr i8, ptr %a.data.73, i64 %t41
  call void @llvm.memcpy.p0.p0.i64(ptr %t74, ptr %a.data.29, i64 %t47, i1 false)
  %t75 = add i64 %t41, %t47  ; past operand 2
  %t76 = getelementptr i8, ptr %a.data.73, i64 %t75
  call void @llvm.memcpy.p0.p0.i64(ptr %t76, ptr %a.data.35, i64 %t54, i1 false)
  %t77 = trunc i64 %t64 to i32
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  store i32 %t59, ptr %a1.first.addr.78
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  store i32 %t77, ptr %a1.last.addr.79
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %a.data.73, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr %a.bounds.72, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12381, {ptr, ptr} %fat.81)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Has_Nul
  ; [sparrow-postgres.adb:135:4]
; ============================================================
define i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12384 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12625 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12384
  ; [sparrow-postgres.adb:135:53]
  ; RETURN from Has_Nul
  ; [sparrow-postgres.adb:135:53]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t6
  ; [sparrow-postgres.adb:135:53]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12384
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %Symbol.last = sub i64 %t20, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t20, 0
  br i1 %Symbol.none, label %L149, label %L146, !prof !5  ; -> loop.exit / loop.init
L146:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L147
L147:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12625  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12625  ; renamed address
  %t27 = load i8, ptr %t28
  %t30 = icmp eq i8 %t27, 0
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L151, label %L150  ; the predicate decides / the domain goes on
L151:
  br label %L145
L150:
  br label %L148
L148:
  %t33 = icmp eq i64 %t25, %Symbol.last
  br i1 %t33, label %L149, label %L152  ; -> loop.exit / loop.inc
L152:
  %t34 = add nsw i64 %t25, 1
  store i64 %t34, ptr %t7
  br label %L147
L149:
  br label %L144
  ; -- the predicate decided the value before the domain ran out
L145:
  store i8 1, ptr %t6
  br label %L144
L144:
  %t35 = load i8, ptr %t6
  ret i8 %t35
}


; ============================================================
; FUNCTION Wants_System_Roots
  ; [sparrow-postgres.adb:156:4]
; ============================================================
define i8 @sparrow__postgres__wants_system_roots_s3862502820({ptr, ptr} %p0) {
entry:
  %url_s12394 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %error_s12395 = alloca i64
  %options_s12396 = alloca ptr, align 8
  %mode_s12397 = alloca i8, align 4
  %roots_s12398 = alloca i8, align 4
  %index_s12399 = alloca i32
  %ss.mark.31 = alloca { ptr, i64, i64 }
  %ss.mark.45 = alloca { ptr, i64, i64 }
  %ss.mark.47 = alloca { ptr, i64, i64 }
  %keyword_s12400 = alloca {ptr, ptr}
  %given_s12401 = alloca {ptr, ptr}
  %t99 = alloca i1  ; whether the elements agree
  %t138 = alloca i1  ; whether the elements agree
  %t185 = alloca i1  ; whether the elements agree
  %t224 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L154, label %L153, !prof !1  ; stack extent probe
L153:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L154
L154:
  store {ptr, ptr} %p0, ptr %url_s12394
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:157:7]
  ; VAR Error : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %error_s12395
  ; [sparrow-postgres.adb:158:7]
  ; CONST Options : ptr
  ; apply PQconninfoParse (function)
  %t9 = load {ptr, ptr}, ptr %url_s12394
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %t8 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t11 = getelementptr i8, ptr %error_s12395, i64 0  ; 'Access
  %t13 = call ptr @sparrow__postgres__pqconninfoparse_s2578621313(i64 %t8, ptr %t11)
  store ptr %t13, ptr %options_s12396
  ; [sparrow-postgres.adb:159:7]
  ; VAR Mode : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %mode_s12397
  ; [sparrow-postgres.adb:160:7]
  ; VAR Roots : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %roots_s12398
  ; [sparrow-postgres.adb:161:7]
  ; VAR Index : i32
  %t16 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t16, ptr %index_s12399
  ; [sparrow-postgres.adb:163:7]
  ; IF statement
  ; -- evaluate condition
  %t17 = load i64, ptr %error_s12395
  %t19 = icmp ne i64 %t17, 0
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L156, label %L157  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L156:
  ; [sparrow-postgres.adb:164:10]
  ; CALL PQfreemem
  ; apply PQfreemem (procedure)
  %t22 = load i64, ptr %error_s12395
  call void @sparrow__postgres__pqfreemem_s3976579171(i64 %t22)
  br label %L155
L157:
  br label %L155
  ; -- END IF
L155:
  ; [sparrow-postgres.adb:166:7]
  ; IF statement
  ; -- evaluate condition
  %t23 = load ptr, ptr %options_s12396
  %t24 = inttoptr i64 0 to ptr
  %t25 = icmp eq ptr %t23, %t24
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L159, label %L160  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L159:
  ; [sparrow-postgres.adb:167:10]
  ; RETURN from Wants_System_Roots
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 0
L160:
  br label %L158
  ; -- END IF
L158:
  ; [sparrow-postgres.adb:169:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L161
  ; -- loop header (L161)
L161:
  %ss.mark.entry.32 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.32, ptr %ss.mark.31
  ; -- WHILE condition
  %t33 = load ptr, ptr %options_s12396
  %t34 = icmp eq ptr %t33, null
  br i1 %t34, label %L164, label %L165, !prof !0
L164:
  br label %L166
L166:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t35)  ; access check (null dereference)
  unreachable
L165:
  %t36 = load i32, ptr %index_s12399, !range !7
  %t37 = zext i32 %t36 to i64
  %a.elt.addr = getelementptr inbounds [56 x i8], ptr %t33, i64 %t37  ; &A (I) (composite component)
  %t39 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t40 = load i64, ptr %t39  ; .Keyword
  %t42 = icmp ne i64 %t40, 0
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L162, label %L163  ; WHILE cond -> body/exit
  ; -- loop body (L162)
L162:
  %ss.mark.entry.46 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.46, ptr %ss.mark.45
  ; [sparrow-postgres.adb:170:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.48 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.48, ptr %ss.mark.47
  ; [sparrow-postgres.adb:171:13]
  ; CONST Keyword : {ptr, ptr}
  ; apply From_C (function)
  %t49 = load ptr, ptr %options_s12396
  %t50 = icmp eq ptr %t49, null
  br i1 %t50, label %L167, label %L168, !prof !0
L167:
  br label %L166  ; access check (null dereference)
L168:
  %t51 = load i32, ptr %index_s12399, !range !7
  %t52 = zext i32 %t51 to i64
  %a.elt.addr.53 = getelementptr inbounds [56 x i8], ptr %t49, i64 %t52  ; &A (I) (composite component)
  %t54 = getelementptr i8, ptr %a.elt.addr.53, i64 0  ; field
  %t55 = load i64, ptr %t54  ; .Keyword
  %t56 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t55)
  store {ptr, ptr} %t56, ptr %keyword_s12400  ; the object IS the result
  ; [sparrow-postgres.adb:172:13]
  ; CONST Given : {ptr, ptr}
  ; apply To_Ada (function)
  %t57 = load ptr, ptr %options_s12396
  %t58 = icmp eq ptr %t57, null
  br i1 %t58, label %L169, label %L170, !prof !0
L169:
  br label %L166  ; access check (null dereference)
L170:
  %t59 = load i32, ptr %index_s12399, !range !7
  %t60 = zext i32 %t59 to i64
  %a.elt.addr.61 = getelementptr inbounds [56 x i8], ptr %t57, i64 %t60  ; &A (I) (composite component)
  %t62 = getelementptr i8, ptr %a.elt.addr.61, i64 24  ; field
  %t63 = load i64, ptr %t62  ; .Value
  %t64 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t63)
  store {ptr, ptr} %t64, ptr %given_s12401  ; the object IS the result
  ; [sparrow-postgres.adb:174:13]
  ; ASSIGN Mode :=
  %t65 = load i8, ptr %mode_s12397, !range !8
  %t66 = icmp ne i8 %t65, 0
  br label %Lorelse_check173
Lorelse_check173:
  br i1 %t66, label %Lorelse_done172, label %Lorelse_right171
Lorelse_right171:
  %t67 = load {ptr, ptr}, ptr %keyword_s12400
  %t68 = getelementptr [7 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %a.bounds = extractvalue {ptr, ptr} %t67, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t76 = sext i32 %a1.first to i64
  %t77 = sext i32 %a1.last to i64
  %t78 = sub i64 %t77, %t76
  %t79 = add i64 %t78, 1
  %t80 = icmp sgt i64 %t76, %t77
  %t81 = select i1 %t80, i64 0, i64 %t79
  %a.bounds.82 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = sext i32 %a1.first.84 to i64
  %t88 = sext i32 %a1.last.86 to i64
  %t89 = sub i64 %t88, %t87
  %t90 = add i64 %t89, 1
  %t91 = icmp sgt i64 %t87, %t88
  %t92 = select i1 %t91, i64 0, i64 %t90
  %t93 = icmp eq i64 %t81, %t92
  %a.data.94 = extractvalue {ptr, ptr} %t67, 0
  %a.data.95 = extractvalue {ptr, ptr} %fat, 0
  %t96 = icmp eq i64 %t81, 0
  %t97 = icmp eq i64 %t92, 0
  %t98 = and i1 %t96, %t97
  store i1 %t93, ptr %t99
  br i1 %t93, label %L174, label %L175
L174:
  %t100 = call i32 @memcmp (ptr %a.data.94, ptr %a.data.95, i64 %t81)
  %t101 = icmp eq i32 %t100, 0
  store i1 %t101, ptr %t99
  br label %L175
L175:
  %t102 = load i1, ptr %t99
  %t103 = or i1 %t98, %t102
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Landthen_check178
Landthen_check178:
  br i1 %t105, label %Landthen_right176, label %Landthen_done177
Landthen_right176:
  %t106 = load {ptr, ptr}, ptr %given_s12401
  %t107 = getelementptr [11 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %t107, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr @.bnd4, 1
  %a.bounds.110 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %a.bounds.110, i32 0
  %a1.first.112 = load i32, ptr %a1.first.addr.111
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.110, i32 1
  %a1.last.114 = load i32, ptr %a1.last.addr.113
  %t115 = sext i32 %a1.first.112 to i64
  %t116 = sext i32 %a1.last.114 to i64
  %t117 = sub i64 %t116, %t115
  %t118 = add i64 %t117, 1
  %t119 = icmp sgt i64 %t115, %t116
  %t120 = select i1 %t119, i64 0, i64 %t118
  %a.bounds.121 = extractvalue {ptr, ptr} %fat.109, 1
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.121, i32 0
  %a1.first.123 = load i32, ptr %a1.first.addr.122
  %a1.last.addr.124 = getelementptr inbounds i32, ptr %a.bounds.121, i32 1
  %a1.last.125 = load i32, ptr %a1.last.addr.124
  %t126 = sext i32 %a1.first.123 to i64
  %t127 = sext i32 %a1.last.125 to i64
  %t128 = sub i64 %t127, %t126
  %t129 = add i64 %t128, 1
  %t130 = icmp sgt i64 %t126, %t127
  %t131 = select i1 %t130, i64 0, i64 %t129
  %t132 = icmp eq i64 %t120, %t131
  %a.data.133 = extractvalue {ptr, ptr} %t106, 0
  %a.data.134 = extractvalue {ptr, ptr} %fat.109, 0
  %t135 = icmp eq i64 %t120, 0
  %t136 = icmp eq i64 %t131, 0
  %t137 = and i1 %t135, %t136
  store i1 %t132, ptr %t138
  br i1 %t132, label %L179, label %L180
L179:
  %t139 = call i32 @memcmp (ptr %a.data.133, ptr %a.data.134, i64 %t120)
  %t140 = icmp eq i32 %t139, 0
  store i1 %t140, ptr %t138
  br label %L180
L180:
  %t141 = load i1, ptr %t138
  %t142 = or i1 %t137, %t141
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br label %Landthen_merge181
Landthen_merge181:
  br label %Landthen_done177
Landthen_done177:
  %t145 = phi i1 [ false, %Landthen_check178 ], [ %t144, %Landthen_merge181 ]
  %t146 = zext i1 %t145 to i8
  %t147 = icmp ne i8 %t146, 0
  br label %Lorelse_merge182
Lorelse_merge182:
  br label %Lorelse_done172
Lorelse_done172:
  %t148 = phi i1 [ true, %Lorelse_check173 ], [ %t147, %Lorelse_merge182 ]
  %t149 = zext i1 %t148 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t149, ptr %mode_s12397  ; assignment
  ; [sparrow-postgres.adb:175:13]
  ; ASSIGN Roots :=
  %t151 = load i8, ptr %roots_s12398, !range !8
  %t152 = icmp ne i8 %t151, 0
  br label %Lorelse_check185
Lorelse_check185:
  br i1 %t152, label %Lorelse_done184, label %Lorelse_right183
Lorelse_right183:
  %t153 = load {ptr, ptr}, ptr %keyword_s12400
  %t154 = getelementptr [11 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.155 = insertvalue {ptr, ptr} undef, ptr %t154, 0
  %fat.156 = insertvalue {ptr, ptr} %fat.data.155, ptr @.bnd5, 1
  %a.bounds.157 = extractvalue {ptr, ptr} %t153, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %t162 = sext i32 %a1.first.159 to i64
  %t163 = sext i32 %a1.last.161 to i64
  %t164 = sub i64 %t163, %t162
  %t165 = add i64 %t164, 1
  %t166 = icmp sgt i64 %t162, %t163
  %t167 = select i1 %t166, i64 0, i64 %t165
  %a.bounds.168 = extractvalue {ptr, ptr} %fat.156, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %t173 = sext i32 %a1.first.170 to i64
  %t174 = sext i32 %a1.last.172 to i64
  %t175 = sub i64 %t174, %t173
  %t176 = add i64 %t175, 1
  %t177 = icmp sgt i64 %t173, %t174
  %t178 = select i1 %t177, i64 0, i64 %t176
  %t179 = icmp eq i64 %t167, %t178
  %a.data.180 = extractvalue {ptr, ptr} %t153, 0
  %a.data.181 = extractvalue {ptr, ptr} %fat.156, 0
  %t182 = icmp eq i64 %t167, 0
  %t183 = icmp eq i64 %t178, 0
  %t184 = and i1 %t182, %t183
  store i1 %t179, ptr %t185
  br i1 %t179, label %L186, label %L187
L186:
  %t186 = call i32 @memcmp (ptr %a.data.180, ptr %a.data.181, i64 %t167)
  %t187 = icmp eq i32 %t186, 0
  store i1 %t187, ptr %t185
  br label %L187
L187:
  %t188 = load i1, ptr %t185
  %t189 = or i1 %t184, %t188
  %t190 = zext i1 %t189 to i8
  %t191 = icmp ne i8 %t190, 0
  br label %Landthen_check190
Landthen_check190:
  br i1 %t191, label %Landthen_right188, label %Landthen_done189
Landthen_right188:
  %t192 = load {ptr, ptr}, ptr %given_s12401
  %t193 = getelementptr [0 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.194 = insertvalue {ptr, ptr} undef, ptr %t193, 0
  %fat.195 = insertvalue {ptr, ptr} %fat.data.194, ptr @.bnd6, 1
  %a.bounds.196 = extractvalue {ptr, ptr} %t192, 1
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.196, i32 0
  %a1.first.198 = load i32, ptr %a1.first.addr.197
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.196, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  %t201 = sext i32 %a1.first.198 to i64
  %t202 = sext i32 %a1.last.200 to i64
  %t203 = sub i64 %t202, %t201
  %t204 = add i64 %t203, 1
  %t205 = icmp sgt i64 %t201, %t202
  %t206 = select i1 %t205, i64 0, i64 %t204
  %a.bounds.207 = extractvalue {ptr, ptr} %fat.195, 1
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.207, i32 0
  %a1.first.209 = load i32, ptr %a1.first.addr.208
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.207, i32 1
  %a1.last.211 = load i32, ptr %a1.last.addr.210
  %t212 = sext i32 %a1.first.209 to i64
  %t213 = sext i32 %a1.last.211 to i64
  %t214 = sub i64 %t213, %t212
  %t215 = add i64 %t214, 1
  %t216 = icmp sgt i64 %t212, %t213
  %t217 = select i1 %t216, i64 0, i64 %t215
  %t218 = icmp eq i64 %t206, %t217
  %a.data.219 = extractvalue {ptr, ptr} %t192, 0
  %a.data.220 = extractvalue {ptr, ptr} %fat.195, 0
  %t221 = icmp eq i64 %t206, 0
  %t222 = icmp eq i64 %t217, 0
  %t223 = and i1 %t221, %t222
  store i1 %t218, ptr %t224
  br i1 %t218, label %L191, label %L192
L191:
  %t225 = call i32 @memcmp (ptr %a.data.219, ptr %a.data.220, i64 %t206)
  %t226 = icmp eq i32 %t225, 0
  store i1 %t226, ptr %t224
  br label %L192
L192:
  %t227 = load i1, ptr %t224
  %t228 = or i1 %t223, %t227
  %t229 = xor i1 %t228, 1
  %t230 = zext i1 %t229 to i8
  %t231 = icmp ne i8 %t230, 0
  br label %Landthen_merge193
Landthen_merge193:
  br label %Landthen_done189
Landthen_done189:
  %t232 = phi i1 [ false, %Landthen_check190 ], [ %t231, %Landthen_merge193 ]
  %t233 = zext i1 %t232 to i8
  %t234 = icmp ne i8 %t233, 0
  br label %Lorelse_merge194
Lorelse_merge194:
  br label %Lorelse_done184
Lorelse_done184:
  %t235 = phi i1 [ true, %Lorelse_check185 ], [ %t234, %Lorelse_merge194 ]
  %t236 = zext i1 %t235 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t236, ptr %roots_s12398  ; assignment
  %ss.mark.held.238 = load { ptr, i64, i64 }, ptr %ss.mark.47
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.238)  ; secondary stack master left
  ; [sparrow-postgres.adb:177:10]
  ; ASSIGN Index :=
  %t239 = load i32, ptr %index_s12399, !range !7
  %t240 = add i32 0, 1
  %t242 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t239, i32 %t240)
  %t243 = extractvalue {i32, i1} %t242, 0
  %t244 = extractvalue {i32, i1} %t242, 1
  br i1 %t244, label %L195, label %L196, !prof !0
L195:
  br label %L166  ; arithmetic overflow
L196:
  %t248 = icmp sge i32 %t243, 0
  %t249 = icmp sle i32 %t243, 2147483647
  %t250 = and i1 %t248, %t249
  br i1 %t250, label %L198, label %L197, !prof !1
L197:
  br label %L166  ; bound check
L198:
  store i32 %t243, ptr %index_s12399  ; assignment
  %ss.mark.held.251 = load { ptr, i64, i64 }, ptr %ss.mark.45
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.251)  ; secondary stack master left
  %ss.mark.held.252 = load { ptr, i64, i64 }, ptr %ss.mark.31
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.252)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L161
  ; -- END LOOP (L163)
L163:
  %ss.mark.held.253 = load { ptr, i64, i64 }, ptr %ss.mark.31
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.253)  ; secondary stack master left
  ; [sparrow-postgres.adb:179:7]
  ; CALL PQconninfoFree
  ; apply PQconninfoFree (procedure)
  %t254 = load ptr, ptr %options_s12396
  call void @sparrow__postgres__pqconninfofree_s2909411809(ptr %t254)
  ; [sparrow-postgres.adb:180:7]
  ; RETURN from Wants_System_Roots
  %t255 = load i8, ptr %mode_s12397, !range !8
  %t256 = icmp ne i8 %t255, 0
  br label %Landthen_check201
Landthen_check201:
  br i1 %t256, label %Landthen_right199, label %Landthen_done200
Landthen_right199:
  %t257 = load i8, ptr %roots_s12398, !range !8
  %t259 = icmp ne i8 %t257, 0
  %t260 = xor i1 %t259, 1
  %t258 = zext i1 %t260 to i8
  %t261 = icmp ne i8 %t258, 0
  br label %Landthen_merge202
Landthen_merge202:
  br label %Landthen_done200
Landthen_done200:
  %t262 = phi i1 [ false, %Landthen_check201 ], [ %t261, %Landthen_merge202 ]
  %t263 = zext i1 %t262 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.264 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.264)  ; leaving every secondary stack master
  ret i8 %t263
}


; ============================================================
; PROCEDURE Connect
  ; [sparrow-postgres.adb:183:4]
; ============================================================
define void @sparrow__postgres__connect_s2398935535(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %url_s12403 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %url_text_s12404 = alloca {ptr, ptr}
  %t15 = alloca i8
  %name_s12405 = alloca {ptr, ptr}
  %t74 = alloca i8
  %name_of_s12406 = alloca {ptr, ptr}
  %t132 = alloca i8
  %auth_s12407 = alloca {ptr, ptr}
  %t190 = alloca i8
  %auth_of_s12408 = alloca {ptr, ptr}
  %t248 = alloca i8
  %roots_s12409 = alloca {ptr, ptr}
  %t306 = alloca i8
  %roots_of_s12410 = alloca {ptr, ptr}
  %t364 = alloca i8
  %database_s12411 = alloca {ptr, ptr}
  %t422 = alloca i8
  %encoding_s12412 = alloca {ptr, ptr}
  %t480 = alloca i8
  %utf8_s12413 = alloca {ptr, ptr}
  %t538 = alloca i8
  %keywords_s12414 = alloca {ptr, ptr}
  %t586 = alloca [6 x i64]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %values_s12415 = alloca {ptr, ptr}
  %t614 = alloca [6 x i64]  ; array aggregate
  %a.bounds.slot.637 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.730 = alloca { ptr, i64, i64 }
  %reason_s12416 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L204, label %L203, !prof !1  ; stack extent probe
L203:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L204
L204:
  %this_s12402 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %url_s12403
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:184:7]
  ; CONST Url_Text : {ptr, ptr}
  %t7 = load {ptr, ptr}, ptr %url_s12403
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t7, 0
  store i8 0, ptr %t15
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  %a.bounds.18 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %fat, 0
  %t24 = sext i32 %a1.first to i64
  %t25 = sext i32 %a1.last to i64
  %t26 = sub i64 %t25, %t24
  %t27 = add i64 %t26, 1
  %t28 = icmp sgt i64 %t24, %t25
  %t29 = select i1 %t28, i64 0, i64 %t27
  %t30 = sext i32 %a1.first.20 to i64
  %t31 = sext i32 %a1.last.22 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = add i64 %t29, %t35
  %t37 = icmp eq i64 %t29, 0
  %t38 = select i1 %t37, i32 %a1.first.20, i32 %a1.first  ; result low (null-left → right's low)
  %t39 = sext i32 %t38 to i64
  %t40 = add i64 %t39, %t36
  %t41 = sub i64 %t40, 1  ; low + total_len - 1
  %t42 = sext i32 %a1.last.22 to i64
  %t43 = select i1 %t37, i64 %t42, i64 %t41  ; result high (null-left → right's high)
  %t44 = icmp ne i64 %t36, 0
  %t46 = sext i32 2147483647 to i64
  %t47 = icmp sgt i64 %t43, %t46
  %t48 = and i1 %t47, %t44  ; upper-bound check (non-null result)
  br i1 %t48, label %L205, label %L206, !prof !0
L205:
  br label %L207
L207:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t49)  ; catenation result upper bound exceeds index subtype
  unreachable
L206:
  %a.block.bytes = add i64 %t36, 8  ; bounds and elements together
  %stack.now.51 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.52 = ptrtoint ptr %stack.now.51 to i64
  %frame.reaches = sub i64 %stack.now.addr.52, %a.block.bytes  ; where this frame reaches
  %stack.floor.54 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.55 = icmp ugt i64 %frame.reaches, %stack.floor.54
  br i1 %stack.fits.55, label %L209, label %L208, !prof !1  ; stack extent probe
L208:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L209
L209:
  %t56 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t56)
  %a.data.57 = getelementptr i8, ptr %t56, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.57, ptr %a.data, i64 %t29, i1 false)
  %t58 = getelementptr i8, ptr %a.data.57, i64 %t29
  call void @llvm.memcpy.p0.p0.i64(ptr %t58, ptr %a.data.23, i64 %t35, i1 false)
  %t59 = trunc i64 %t43 to i32
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %t56, i32 0
  store i32 %t38, ptr %a1.first.addr.60
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %t56, i32 1
  store i32 %t59, ptr %a1.last.addr.61
  %fat.data.62 = insertvalue {ptr, ptr} undef, ptr %a.data.57, 0
  %fat.63 = insertvalue {ptr, ptr} %fat.data.62, ptr %t56, 1
  store {ptr, ptr} %fat.63, ptr %url_text_s12404  ; the object IS the result
  ; [sparrow-postgres.adb:186:7]
  ; CONST Name : {ptr, ptr}
  %t64 = getelementptr [16 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr @.bnd8, 1
  %a.bounds.68 = extractvalue {ptr, ptr} %fat.66, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %a.data.73 = extractvalue {ptr, ptr} %fat.66, 0
  store i8 0, ptr %t74
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd9, 1
  %a.bounds.77 = extractvalue {ptr, ptr} %fat.76, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %a.data.82 = extractvalue {ptr, ptr} %fat.76, 0
  %t83 = sext i32 %a1.first.70 to i64
  %t84 = sext i32 %a1.last.72 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t89 = sext i32 %a1.first.79 to i64
  %t90 = sext i32 %a1.last.81 to i64
  %t91 = sub i64 %t90, %t89
  %t92 = add i64 %t91, 1
  %t93 = icmp sgt i64 %t89, %t90
  %t94 = select i1 %t93, i64 0, i64 %t92
  %t95 = add i64 %t88, %t94
  %t96 = icmp eq i64 %t88, 0
  %t97 = select i1 %t96, i32 %a1.first.79, i32 %a1.first.70  ; result low (null-left → right's low)
  %t98 = sext i32 %t97 to i64
  %t99 = add i64 %t98, %t95
  %t100 = sub i64 %t99, 1  ; low + total_len - 1
  %t101 = sext i32 %a1.last.81 to i64
  %t102 = select i1 %t96, i64 %t101, i64 %t100  ; result high (null-left → right's high)
  %t103 = icmp ne i64 %t95, 0
  %t105 = sext i32 2147483647 to i64
  %t106 = icmp sgt i64 %t102, %t105
  %t107 = and i1 %t106, %t103  ; upper-bound check (non-null result)
  br i1 %t107, label %L210, label %L211, !prof !0
L210:
  br label %L207  ; catenation result upper bound exceeds index subtype
L211:
  %a.block.bytes.108 = add i64 %t95, 8  ; bounds and elements together
  %stack.now.109 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.110 = ptrtoint ptr %stack.now.109 to i64
  %frame.reaches.111 = sub i64 %stack.now.addr.110, %a.block.bytes.108  ; where this frame reaches
  %stack.floor.112 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.113 = icmp ugt i64 %frame.reaches.111, %stack.floor.112
  br i1 %stack.fits.113, label %L213, label %L212, !prof !1  ; stack extent probe
L212:
  call void @__ada_stack_check(i64 %a.block.bytes.108)  ; storage exhaustion check
  br label %L213
L213:
  %t114 = alloca i8, i64 %a.block.bytes.108, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t114)
  %a.data.115 = getelementptr i8, ptr %t114, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.115, ptr %a.data.73, i64 %t88, i1 false)
  %t116 = getelementptr i8, ptr %a.data.115, i64 %t88
  call void @llvm.memcpy.p0.p0.i64(ptr %t116, ptr %a.data.82, i64 %t94, i1 false)
  %t117 = trunc i64 %t102 to i32
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %t114, i32 0
  store i32 %t97, ptr %a1.first.addr.118
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %t114, i32 1
  store i32 %t117, ptr %a1.last.addr.119
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %a.data.115, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr %t114, 1
  store {ptr, ptr} %fat.121, ptr %name_s12405  ; the object IS the result
  ; [sparrow-postgres.adb:187:7]
  ; CONST Name_Of : {ptr, ptr}
  %t122 = getelementptr [7 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %t122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr @.bnd10, 1
  %a.bounds.126 = extractvalue {ptr, ptr} %fat.124, 1
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  %a1.last.130 = load i32, ptr %a1.last.addr.129
  %a.data.131 = extractvalue {ptr, ptr} %fat.124, 0
  store i8 0, ptr %t132
  %fat.data.133 = insertvalue {ptr, ptr} undef, ptr %t132, 0
  %fat.134 = insertvalue {ptr, ptr} %fat.data.133, ptr @.bnd11, 1
  %a.bounds.135 = extractvalue {ptr, ptr} %fat.134, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %a.data.140 = extractvalue {ptr, ptr} %fat.134, 0
  %t141 = sext i32 %a1.first.128 to i64
  %t142 = sext i32 %a1.last.130 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = sext i32 %a1.first.137 to i64
  %t148 = sext i32 %a1.last.139 to i64
  %t149 = sub i64 %t148, %t147
  %t150 = add i64 %t149, 1
  %t151 = icmp sgt i64 %t147, %t148
  %t152 = select i1 %t151, i64 0, i64 %t150
  %t153 = add i64 %t146, %t152
  %t154 = icmp eq i64 %t146, 0
  %t155 = select i1 %t154, i32 %a1.first.137, i32 %a1.first.128  ; result low (null-left → right's low)
  %t156 = sext i32 %t155 to i64
  %t157 = add i64 %t156, %t153
  %t158 = sub i64 %t157, 1  ; low + total_len - 1
  %t159 = sext i32 %a1.last.139 to i64
  %t160 = select i1 %t154, i64 %t159, i64 %t158  ; result high (null-left → right's high)
  %t161 = icmp ne i64 %t153, 0
  %t163 = sext i32 2147483647 to i64
  %t164 = icmp sgt i64 %t160, %t163
  %t165 = and i1 %t164, %t161  ; upper-bound check (non-null result)
  br i1 %t165, label %L214, label %L215, !prof !0
L214:
  br label %L207  ; catenation result upper bound exceeds index subtype
L215:
  %a.block.bytes.166 = add i64 %t153, 8  ; bounds and elements together
  %stack.now.167 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.168 = ptrtoint ptr %stack.now.167 to i64
  %frame.reaches.169 = sub i64 %stack.now.addr.168, %a.block.bytes.166  ; where this frame reaches
  %stack.floor.170 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.171 = icmp ugt i64 %frame.reaches.169, %stack.floor.170
  br i1 %stack.fits.171, label %L217, label %L216, !prof !1  ; stack extent probe
L216:
  call void @__ada_stack_check(i64 %a.block.bytes.166)  ; storage exhaustion check
  br label %L217
L217:
  %t172 = alloca i8, i64 %a.block.bytes.166, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t172)
  %a.data.173 = getelementptr i8, ptr %t172, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.173, ptr %a.data.131, i64 %t146, i1 false)
  %t174 = getelementptr i8, ptr %a.data.173, i64 %t146
  call void @llvm.memcpy.p0.p0.i64(ptr %t174, ptr %a.data.140, i64 %t152, i1 false)
  %t175 = trunc i64 %t160 to i32
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %t172, i32 0
  store i32 %t155, ptr %a1.first.addr.176
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %t172, i32 1
  store i32 %t175, ptr %a1.last.addr.177
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.173, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %t172, 1
  store {ptr, ptr} %fat.179, ptr %name_of_s12406  ; the object IS the result
  ; [sparrow-postgres.adb:188:7]
  ; CONST Auth : {ptr, ptr}
  %t180 = getelementptr [12 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.181 = insertvalue {ptr, ptr} undef, ptr %t180, 0
  %fat.182 = insertvalue {ptr, ptr} %fat.data.181, ptr @.bnd12, 1
  %a.bounds.184 = extractvalue {ptr, ptr} %fat.182, 1
  %a1.first.addr.185 = getelementptr inbounds i32, ptr %a.bounds.184, i32 0
  %a1.first.186 = load i32, ptr %a1.first.addr.185
  %a1.last.addr.187 = getelementptr inbounds i32, ptr %a.bounds.184, i32 1
  %a1.last.188 = load i32, ptr %a1.last.addr.187
  %a.data.189 = extractvalue {ptr, ptr} %fat.182, 0
  store i8 0, ptr %t190
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %t190, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr @.bnd13, 1
  %a.bounds.193 = extractvalue {ptr, ptr} %fat.192, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %a.data.198 = extractvalue {ptr, ptr} %fat.192, 0
  %t199 = sext i32 %a1.first.186 to i64
  %t200 = sext i32 %a1.last.188 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = sext i32 %a1.first.195 to i64
  %t206 = sext i32 %a1.last.197 to i64
  %t207 = sub i64 %t206, %t205
  %t208 = add i64 %t207, 1
  %t209 = icmp sgt i64 %t205, %t206
  %t210 = select i1 %t209, i64 0, i64 %t208
  %t211 = add i64 %t204, %t210
  %t212 = icmp eq i64 %t204, 0
  %t213 = select i1 %t212, i32 %a1.first.195, i32 %a1.first.186  ; result low (null-left → right's low)
  %t214 = sext i32 %t213 to i64
  %t215 = add i64 %t214, %t211
  %t216 = sub i64 %t215, 1  ; low + total_len - 1
  %t217 = sext i32 %a1.last.197 to i64
  %t218 = select i1 %t212, i64 %t217, i64 %t216  ; result high (null-left → right's high)
  %t219 = icmp ne i64 %t211, 0
  %t221 = sext i32 2147483647 to i64
  %t222 = icmp sgt i64 %t218, %t221
  %t223 = and i1 %t222, %t219  ; upper-bound check (non-null result)
  br i1 %t223, label %L218, label %L219, !prof !0
L218:
  br label %L207  ; catenation result upper bound exceeds index subtype
L219:
  %a.block.bytes.224 = add i64 %t211, 8  ; bounds and elements together
  %stack.now.225 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.226 = ptrtoint ptr %stack.now.225 to i64
  %frame.reaches.227 = sub i64 %stack.now.addr.226, %a.block.bytes.224  ; where this frame reaches
  %stack.floor.228 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.229 = icmp ugt i64 %frame.reaches.227, %stack.floor.228
  br i1 %stack.fits.229, label %L221, label %L220, !prof !1  ; stack extent probe
L220:
  call void @__ada_stack_check(i64 %a.block.bytes.224)  ; storage exhaustion check
  br label %L221
L221:
  %t230 = alloca i8, i64 %a.block.bytes.224, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t230)
  %a.data.231 = getelementptr i8, ptr %t230, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.231, ptr %a.data.189, i64 %t204, i1 false)
  %t232 = getelementptr i8, ptr %a.data.231, i64 %t204
  call void @llvm.memcpy.p0.p0.i64(ptr %t232, ptr %a.data.198, i64 %t210, i1 false)
  %t233 = trunc i64 %t218 to i32
  %a1.first.addr.234 = getelementptr inbounds i32, ptr %t230, i32 0
  store i32 %t213, ptr %a1.first.addr.234
  %a1.last.addr.235 = getelementptr inbounds i32, ptr %t230, i32 1
  store i32 %t233, ptr %a1.last.addr.235
  %fat.data.236 = insertvalue {ptr, ptr} undef, ptr %a.data.231, 0
  %fat.237 = insertvalue {ptr, ptr} %fat.data.236, ptr %t230, 1
  store {ptr, ptr} %fat.237, ptr %auth_s12407  ; the object IS the result
  ; [sparrow-postgres.adb:189:7]
  ; CONST Auth_Of : {ptr, ptr}
  %t238 = getelementptr [14 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.239 = insertvalue {ptr, ptr} undef, ptr %t238, 0
  %fat.240 = insertvalue {ptr, ptr} %fat.data.239, ptr @.bnd14, 1
  %a.bounds.242 = extractvalue {ptr, ptr} %fat.240, 1
  %a1.first.addr.243 = getelementptr inbounds i32, ptr %a.bounds.242, i32 0
  %a1.first.244 = load i32, ptr %a1.first.addr.243
  %a1.last.addr.245 = getelementptr inbounds i32, ptr %a.bounds.242, i32 1
  %a1.last.246 = load i32, ptr %a1.last.addr.245
  %a.data.247 = extractvalue {ptr, ptr} %fat.240, 0
  store i8 0, ptr %t248
  %fat.data.249 = insertvalue {ptr, ptr} undef, ptr %t248, 0
  %fat.250 = insertvalue {ptr, ptr} %fat.data.249, ptr @.bnd15, 1
  %a.bounds.251 = extractvalue {ptr, ptr} %fat.250, 1
  %a1.first.addr.252 = getelementptr inbounds i32, ptr %a.bounds.251, i32 0
  %a1.first.253 = load i32, ptr %a1.first.addr.252
  %a1.last.addr.254 = getelementptr inbounds i32, ptr %a.bounds.251, i32 1
  %a1.last.255 = load i32, ptr %a1.last.addr.254
  %a.data.256 = extractvalue {ptr, ptr} %fat.250, 0
  %t257 = sext i32 %a1.first.244 to i64
  %t258 = sext i32 %a1.last.246 to i64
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
  %t271 = select i1 %t270, i32 %a1.first.253, i32 %a1.first.244  ; result low (null-left → right's low)
  %t272 = sext i32 %t271 to i64
  %t273 = add i64 %t272, %t269
  %t274 = sub i64 %t273, 1  ; low + total_len - 1
  %t275 = sext i32 %a1.last.255 to i64
  %t276 = select i1 %t270, i64 %t275, i64 %t274  ; result high (null-left → right's high)
  %t277 = icmp ne i64 %t269, 0
  %t279 = sext i32 2147483647 to i64
  %t280 = icmp sgt i64 %t276, %t279
  %t281 = and i1 %t280, %t277  ; upper-bound check (non-null result)
  br i1 %t281, label %L222, label %L223, !prof !0
L222:
  br label %L207  ; catenation result upper bound exceeds index subtype
L223:
  %a.block.bytes.282 = add i64 %t269, 8  ; bounds and elements together
  %stack.now.283 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.284 = ptrtoint ptr %stack.now.283 to i64
  %frame.reaches.285 = sub i64 %stack.now.addr.284, %a.block.bytes.282  ; where this frame reaches
  %stack.floor.286 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.287 = icmp ugt i64 %frame.reaches.285, %stack.floor.286
  br i1 %stack.fits.287, label %L225, label %L224, !prof !1  ; stack extent probe
L224:
  call void @__ada_stack_check(i64 %a.block.bytes.282)  ; storage exhaustion check
  br label %L225
L225:
  %t288 = alloca i8, i64 %a.block.bytes.282, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t288)
  %a.data.289 = getelementptr i8, ptr %t288, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.289, ptr %a.data.247, i64 %t262, i1 false)
  %t290 = getelementptr i8, ptr %a.data.289, i64 %t262
  call void @llvm.memcpy.p0.p0.i64(ptr %t290, ptr %a.data.256, i64 %t268, i1 false)
  %t291 = trunc i64 %t276 to i32
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %t288, i32 0
  store i32 %t271, ptr %a1.first.addr.292
  %a1.last.addr.293 = getelementptr inbounds i32, ptr %t288, i32 1
  store i32 %t291, ptr %a1.last.addr.293
  %fat.data.294 = insertvalue {ptr, ptr} undef, ptr %a.data.289, 0
  %fat.295 = insertvalue {ptr, ptr} %fat.data.294, ptr %t288, 1
  store {ptr, ptr} %fat.295, ptr %auth_of_s12408  ; the object IS the result
  ; [sparrow-postgres.adb:190:7]
  ; CONST Roots : {ptr, ptr}
  %t296 = getelementptr [11 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.297 = insertvalue {ptr, ptr} undef, ptr %t296, 0
  %fat.298 = insertvalue {ptr, ptr} %fat.data.297, ptr @.bnd16, 1
  %a.bounds.300 = extractvalue {ptr, ptr} %fat.298, 1
  %a1.first.addr.301 = getelementptr inbounds i32, ptr %a.bounds.300, i32 0
  %a1.first.302 = load i32, ptr %a1.first.addr.301
  %a1.last.addr.303 = getelementptr inbounds i32, ptr %a.bounds.300, i32 1
  %a1.last.304 = load i32, ptr %a1.last.addr.303
  %a.data.305 = extractvalue {ptr, ptr} %fat.298, 0
  store i8 0, ptr %t306
  %fat.data.307 = insertvalue {ptr, ptr} undef, ptr %t306, 0
  %fat.308 = insertvalue {ptr, ptr} %fat.data.307, ptr @.bnd17, 1
  %a.bounds.309 = extractvalue {ptr, ptr} %fat.308, 1
  %a1.first.addr.310 = getelementptr inbounds i32, ptr %a.bounds.309, i32 0
  %a1.first.311 = load i32, ptr %a1.first.addr.310
  %a1.last.addr.312 = getelementptr inbounds i32, ptr %a.bounds.309, i32 1
  %a1.last.313 = load i32, ptr %a1.last.addr.312
  %a.data.314 = extractvalue {ptr, ptr} %fat.308, 0
  %t315 = sext i32 %a1.first.302 to i64
  %t316 = sext i32 %a1.last.304 to i64
  %t317 = sub i64 %t316, %t315
  %t318 = add i64 %t317, 1
  %t319 = icmp sgt i64 %t315, %t316
  %t320 = select i1 %t319, i64 0, i64 %t318
  %t321 = sext i32 %a1.first.311 to i64
  %t322 = sext i32 %a1.last.313 to i64
  %t323 = sub i64 %t322, %t321
  %t324 = add i64 %t323, 1
  %t325 = icmp sgt i64 %t321, %t322
  %t326 = select i1 %t325, i64 0, i64 %t324
  %t327 = add i64 %t320, %t326
  %t328 = icmp eq i64 %t320, 0
  %t329 = select i1 %t328, i32 %a1.first.311, i32 %a1.first.302  ; result low (null-left → right's low)
  %t330 = sext i32 %t329 to i64
  %t331 = add i64 %t330, %t327
  %t332 = sub i64 %t331, 1  ; low + total_len - 1
  %t333 = sext i32 %a1.last.313 to i64
  %t334 = select i1 %t328, i64 %t333, i64 %t332  ; result high (null-left → right's high)
  %t335 = icmp ne i64 %t327, 0
  %t337 = sext i32 2147483647 to i64
  %t338 = icmp sgt i64 %t334, %t337
  %t339 = and i1 %t338, %t335  ; upper-bound check (non-null result)
  br i1 %t339, label %L226, label %L227, !prof !0
L226:
  br label %L207  ; catenation result upper bound exceeds index subtype
L227:
  %a.block.bytes.340 = add i64 %t327, 8  ; bounds and elements together
  %stack.now.341 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.342 = ptrtoint ptr %stack.now.341 to i64
  %frame.reaches.343 = sub i64 %stack.now.addr.342, %a.block.bytes.340  ; where this frame reaches
  %stack.floor.344 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.345 = icmp ugt i64 %frame.reaches.343, %stack.floor.344
  br i1 %stack.fits.345, label %L229, label %L228, !prof !1  ; stack extent probe
L228:
  call void @__ada_stack_check(i64 %a.block.bytes.340)  ; storage exhaustion check
  br label %L229
L229:
  %t346 = alloca i8, i64 %a.block.bytes.340, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t346)
  %a.data.347 = getelementptr i8, ptr %t346, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.347, ptr %a.data.305, i64 %t320, i1 false)
  %t348 = getelementptr i8, ptr %a.data.347, i64 %t320
  call void @llvm.memcpy.p0.p0.i64(ptr %t348, ptr %a.data.314, i64 %t326, i1 false)
  %t349 = trunc i64 %t334 to i32
  %a1.first.addr.350 = getelementptr inbounds i32, ptr %t346, i32 0
  store i32 %t329, ptr %a1.first.addr.350
  %a1.last.addr.351 = getelementptr inbounds i32, ptr %t346, i32 1
  store i32 %t349, ptr %a1.last.addr.351
  %fat.data.352 = insertvalue {ptr, ptr} undef, ptr %a.data.347, 0
  %fat.353 = insertvalue {ptr, ptr} %fat.data.352, ptr %t346, 1
  store {ptr, ptr} %fat.353, ptr %roots_s12409  ; the object IS the result
  ; [sparrow-postgres.adb:191:7]
  ; CONST Roots_Of : {ptr, ptr}
  %t354 = getelementptr [6 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.355 = insertvalue {ptr, ptr} undef, ptr %t354, 0
  %fat.356 = insertvalue {ptr, ptr} %fat.data.355, ptr @.bnd18, 1
  %a.bounds.358 = extractvalue {ptr, ptr} %fat.356, 1
  %a1.first.addr.359 = getelementptr inbounds i32, ptr %a.bounds.358, i32 0
  %a1.first.360 = load i32, ptr %a1.first.addr.359
  %a1.last.addr.361 = getelementptr inbounds i32, ptr %a.bounds.358, i32 1
  %a1.last.362 = load i32, ptr %a1.last.addr.361
  %a.data.363 = extractvalue {ptr, ptr} %fat.356, 0
  store i8 0, ptr %t364
  %fat.data.365 = insertvalue {ptr, ptr} undef, ptr %t364, 0
  %fat.366 = insertvalue {ptr, ptr} %fat.data.365, ptr @.bnd19, 1
  %a.bounds.367 = extractvalue {ptr, ptr} %fat.366, 1
  %a1.first.addr.368 = getelementptr inbounds i32, ptr %a.bounds.367, i32 0
  %a1.first.369 = load i32, ptr %a1.first.addr.368
  %a1.last.addr.370 = getelementptr inbounds i32, ptr %a.bounds.367, i32 1
  %a1.last.371 = load i32, ptr %a1.last.addr.370
  %a.data.372 = extractvalue {ptr, ptr} %fat.366, 0
  %t373 = sext i32 %a1.first.360 to i64
  %t374 = sext i32 %a1.last.362 to i64
  %t375 = sub i64 %t374, %t373
  %t376 = add i64 %t375, 1
  %t377 = icmp sgt i64 %t373, %t374
  %t378 = select i1 %t377, i64 0, i64 %t376
  %t379 = sext i32 %a1.first.369 to i64
  %t380 = sext i32 %a1.last.371 to i64
  %t381 = sub i64 %t380, %t379
  %t382 = add i64 %t381, 1
  %t383 = icmp sgt i64 %t379, %t380
  %t384 = select i1 %t383, i64 0, i64 %t382
  %t385 = add i64 %t378, %t384
  %t386 = icmp eq i64 %t378, 0
  %t387 = select i1 %t386, i32 %a1.first.369, i32 %a1.first.360  ; result low (null-left → right's low)
  %t388 = sext i32 %t387 to i64
  %t389 = add i64 %t388, %t385
  %t390 = sub i64 %t389, 1  ; low + total_len - 1
  %t391 = sext i32 %a1.last.371 to i64
  %t392 = select i1 %t386, i64 %t391, i64 %t390  ; result high (null-left → right's high)
  %t393 = icmp ne i64 %t385, 0
  %t395 = sext i32 2147483647 to i64
  %t396 = icmp sgt i64 %t392, %t395
  %t397 = and i1 %t396, %t393  ; upper-bound check (non-null result)
  br i1 %t397, label %L230, label %L231, !prof !0
L230:
  br label %L207  ; catenation result upper bound exceeds index subtype
L231:
  %a.block.bytes.398 = add i64 %t385, 8  ; bounds and elements together
  %stack.now.399 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.400 = ptrtoint ptr %stack.now.399 to i64
  %frame.reaches.401 = sub i64 %stack.now.addr.400, %a.block.bytes.398  ; where this frame reaches
  %stack.floor.402 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.403 = icmp ugt i64 %frame.reaches.401, %stack.floor.402
  br i1 %stack.fits.403, label %L233, label %L232, !prof !1  ; stack extent probe
L232:
  call void @__ada_stack_check(i64 %a.block.bytes.398)  ; storage exhaustion check
  br label %L233
L233:
  %t404 = alloca i8, i64 %a.block.bytes.398, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t404)
  %a.data.405 = getelementptr i8, ptr %t404, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.405, ptr %a.data.363, i64 %t378, i1 false)
  %t406 = getelementptr i8, ptr %a.data.405, i64 %t378
  call void @llvm.memcpy.p0.p0.i64(ptr %t406, ptr %a.data.372, i64 %t384, i1 false)
  %t407 = trunc i64 %t392 to i32
  %a1.first.addr.408 = getelementptr inbounds i32, ptr %t404, i32 0
  store i32 %t387, ptr %a1.first.addr.408
  %a1.last.addr.409 = getelementptr inbounds i32, ptr %t404, i32 1
  store i32 %t407, ptr %a1.last.addr.409
  %fat.data.410 = insertvalue {ptr, ptr} undef, ptr %a.data.405, 0
  %fat.411 = insertvalue {ptr, ptr} %fat.data.410, ptr %t404, 1
  store {ptr, ptr} %fat.411, ptr %roots_of_s12410  ; the object IS the result
  ; [sparrow-postgres.adb:192:7]
  ; CONST Database : {ptr, ptr}
  %t412 = getelementptr [6 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.413 = insertvalue {ptr, ptr} undef, ptr %t412, 0
  %fat.414 = insertvalue {ptr, ptr} %fat.data.413, ptr @.bnd20, 1
  %a.bounds.416 = extractvalue {ptr, ptr} %fat.414, 1
  %a1.first.addr.417 = getelementptr inbounds i32, ptr %a.bounds.416, i32 0
  %a1.first.418 = load i32, ptr %a1.first.addr.417
  %a1.last.addr.419 = getelementptr inbounds i32, ptr %a.bounds.416, i32 1
  %a1.last.420 = load i32, ptr %a1.last.addr.419
  %a.data.421 = extractvalue {ptr, ptr} %fat.414, 0
  store i8 0, ptr %t422
  %fat.data.423 = insertvalue {ptr, ptr} undef, ptr %t422, 0
  %fat.424 = insertvalue {ptr, ptr} %fat.data.423, ptr @.bnd21, 1
  %a.bounds.425 = extractvalue {ptr, ptr} %fat.424, 1
  %a1.first.addr.426 = getelementptr inbounds i32, ptr %a.bounds.425, i32 0
  %a1.first.427 = load i32, ptr %a1.first.addr.426
  %a1.last.addr.428 = getelementptr inbounds i32, ptr %a.bounds.425, i32 1
  %a1.last.429 = load i32, ptr %a1.last.addr.428
  %a.data.430 = extractvalue {ptr, ptr} %fat.424, 0
  %t431 = sext i32 %a1.first.418 to i64
  %t432 = sext i32 %a1.last.420 to i64
  %t433 = sub i64 %t432, %t431
  %t434 = add i64 %t433, 1
  %t435 = icmp sgt i64 %t431, %t432
  %t436 = select i1 %t435, i64 0, i64 %t434
  %t437 = sext i32 %a1.first.427 to i64
  %t438 = sext i32 %a1.last.429 to i64
  %t439 = sub i64 %t438, %t437
  %t440 = add i64 %t439, 1
  %t441 = icmp sgt i64 %t437, %t438
  %t442 = select i1 %t441, i64 0, i64 %t440
  %t443 = add i64 %t436, %t442
  %t444 = icmp eq i64 %t436, 0
  %t445 = select i1 %t444, i32 %a1.first.427, i32 %a1.first.418  ; result low (null-left → right's low)
  %t446 = sext i32 %t445 to i64
  %t447 = add i64 %t446, %t443
  %t448 = sub i64 %t447, 1  ; low + total_len - 1
  %t449 = sext i32 %a1.last.429 to i64
  %t450 = select i1 %t444, i64 %t449, i64 %t448  ; result high (null-left → right's high)
  %t451 = icmp ne i64 %t443, 0
  %t453 = sext i32 2147483647 to i64
  %t454 = icmp sgt i64 %t450, %t453
  %t455 = and i1 %t454, %t451  ; upper-bound check (non-null result)
  br i1 %t455, label %L234, label %L235, !prof !0
L234:
  br label %L207  ; catenation result upper bound exceeds index subtype
L235:
  %a.block.bytes.456 = add i64 %t443, 8  ; bounds and elements together
  %stack.now.457 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.458 = ptrtoint ptr %stack.now.457 to i64
  %frame.reaches.459 = sub i64 %stack.now.addr.458, %a.block.bytes.456  ; where this frame reaches
  %stack.floor.460 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.461 = icmp ugt i64 %frame.reaches.459, %stack.floor.460
  br i1 %stack.fits.461, label %L237, label %L236, !prof !1  ; stack extent probe
L236:
  call void @__ada_stack_check(i64 %a.block.bytes.456)  ; storage exhaustion check
  br label %L237
L237:
  %t462 = alloca i8, i64 %a.block.bytes.456, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t462)
  %a.data.463 = getelementptr i8, ptr %t462, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.463, ptr %a.data.421, i64 %t436, i1 false)
  %t464 = getelementptr i8, ptr %a.data.463, i64 %t436
  call void @llvm.memcpy.p0.p0.i64(ptr %t464, ptr %a.data.430, i64 %t442, i1 false)
  %t465 = trunc i64 %t450 to i32
  %a1.first.addr.466 = getelementptr inbounds i32, ptr %t462, i32 0
  store i32 %t445, ptr %a1.first.addr.466
  %a1.last.addr.467 = getelementptr inbounds i32, ptr %t462, i32 1
  store i32 %t465, ptr %a1.last.addr.467
  %fat.data.468 = insertvalue {ptr, ptr} undef, ptr %a.data.463, 0
  %fat.469 = insertvalue {ptr, ptr} %fat.data.468, ptr %t462, 1
  store {ptr, ptr} %fat.469, ptr %database_s12411  ; the object IS the result
  ; [sparrow-postgres.adb:193:7]
  ; CONST Encoding : {ptr, ptr}
  %t470 = getelementptr [15 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.471 = insertvalue {ptr, ptr} undef, ptr %t470, 0
  %fat.472 = insertvalue {ptr, ptr} %fat.data.471, ptr @.bnd22, 1
  %a.bounds.474 = extractvalue {ptr, ptr} %fat.472, 1
  %a1.first.addr.475 = getelementptr inbounds i32, ptr %a.bounds.474, i32 0
  %a1.first.476 = load i32, ptr %a1.first.addr.475
  %a1.last.addr.477 = getelementptr inbounds i32, ptr %a.bounds.474, i32 1
  %a1.last.478 = load i32, ptr %a1.last.addr.477
  %a.data.479 = extractvalue {ptr, ptr} %fat.472, 0
  store i8 0, ptr %t480
  %fat.data.481 = insertvalue {ptr, ptr} undef, ptr %t480, 0
  %fat.482 = insertvalue {ptr, ptr} %fat.data.481, ptr @.bnd23, 1
  %a.bounds.483 = extractvalue {ptr, ptr} %fat.482, 1
  %a1.first.addr.484 = getelementptr inbounds i32, ptr %a.bounds.483, i32 0
  %a1.first.485 = load i32, ptr %a1.first.addr.484
  %a1.last.addr.486 = getelementptr inbounds i32, ptr %a.bounds.483, i32 1
  %a1.last.487 = load i32, ptr %a1.last.addr.486
  %a.data.488 = extractvalue {ptr, ptr} %fat.482, 0
  %t489 = sext i32 %a1.first.476 to i64
  %t490 = sext i32 %a1.last.478 to i64
  %t491 = sub i64 %t490, %t489
  %t492 = add i64 %t491, 1
  %t493 = icmp sgt i64 %t489, %t490
  %t494 = select i1 %t493, i64 0, i64 %t492
  %t495 = sext i32 %a1.first.485 to i64
  %t496 = sext i32 %a1.last.487 to i64
  %t497 = sub i64 %t496, %t495
  %t498 = add i64 %t497, 1
  %t499 = icmp sgt i64 %t495, %t496
  %t500 = select i1 %t499, i64 0, i64 %t498
  %t501 = add i64 %t494, %t500
  %t502 = icmp eq i64 %t494, 0
  %t503 = select i1 %t502, i32 %a1.first.485, i32 %a1.first.476  ; result low (null-left → right's low)
  %t504 = sext i32 %t503 to i64
  %t505 = add i64 %t504, %t501
  %t506 = sub i64 %t505, 1  ; low + total_len - 1
  %t507 = sext i32 %a1.last.487 to i64
  %t508 = select i1 %t502, i64 %t507, i64 %t506  ; result high (null-left → right's high)
  %t509 = icmp ne i64 %t501, 0
  %t511 = sext i32 2147483647 to i64
  %t512 = icmp sgt i64 %t508, %t511
  %t513 = and i1 %t512, %t509  ; upper-bound check (non-null result)
  br i1 %t513, label %L238, label %L239, !prof !0
L238:
  br label %L207  ; catenation result upper bound exceeds index subtype
L239:
  %a.block.bytes.514 = add i64 %t501, 8  ; bounds and elements together
  %stack.now.515 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.516 = ptrtoint ptr %stack.now.515 to i64
  %frame.reaches.517 = sub i64 %stack.now.addr.516, %a.block.bytes.514  ; where this frame reaches
  %stack.floor.518 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.519 = icmp ugt i64 %frame.reaches.517, %stack.floor.518
  br i1 %stack.fits.519, label %L241, label %L240, !prof !1  ; stack extent probe
L240:
  call void @__ada_stack_check(i64 %a.block.bytes.514)  ; storage exhaustion check
  br label %L241
L241:
  %t520 = alloca i8, i64 %a.block.bytes.514, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t520)
  %a.data.521 = getelementptr i8, ptr %t520, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.521, ptr %a.data.479, i64 %t494, i1 false)
  %t522 = getelementptr i8, ptr %a.data.521, i64 %t494
  call void @llvm.memcpy.p0.p0.i64(ptr %t522, ptr %a.data.488, i64 %t500, i1 false)
  %t523 = trunc i64 %t508 to i32
  %a1.first.addr.524 = getelementptr inbounds i32, ptr %t520, i32 0
  store i32 %t503, ptr %a1.first.addr.524
  %a1.last.addr.525 = getelementptr inbounds i32, ptr %t520, i32 1
  store i32 %t523, ptr %a1.last.addr.525
  %fat.data.526 = insertvalue {ptr, ptr} undef, ptr %a.data.521, 0
  %fat.527 = insertvalue {ptr, ptr} %fat.data.526, ptr %t520, 1
  store {ptr, ptr} %fat.527, ptr %encoding_s12412  ; the object IS the result
  ; [sparrow-postgres.adb:194:7]
  ; CONST Utf8 : {ptr, ptr}
  %t528 = getelementptr [4 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.529 = insertvalue {ptr, ptr} undef, ptr %t528, 0
  %fat.530 = insertvalue {ptr, ptr} %fat.data.529, ptr @.bnd24, 1
  %a.bounds.532 = extractvalue {ptr, ptr} %fat.530, 1
  %a1.first.addr.533 = getelementptr inbounds i32, ptr %a.bounds.532, i32 0
  %a1.first.534 = load i32, ptr %a1.first.addr.533
  %a1.last.addr.535 = getelementptr inbounds i32, ptr %a.bounds.532, i32 1
  %a1.last.536 = load i32, ptr %a1.last.addr.535
  %a.data.537 = extractvalue {ptr, ptr} %fat.530, 0
  store i8 0, ptr %t538
  %fat.data.539 = insertvalue {ptr, ptr} undef, ptr %t538, 0
  %fat.540 = insertvalue {ptr, ptr} %fat.data.539, ptr @.bnd25, 1
  %a.bounds.541 = extractvalue {ptr, ptr} %fat.540, 1
  %a1.first.addr.542 = getelementptr inbounds i32, ptr %a.bounds.541, i32 0
  %a1.first.543 = load i32, ptr %a1.first.addr.542
  %a1.last.addr.544 = getelementptr inbounds i32, ptr %a.bounds.541, i32 1
  %a1.last.545 = load i32, ptr %a1.last.addr.544
  %a.data.546 = extractvalue {ptr, ptr} %fat.540, 0
  %t547 = sext i32 %a1.first.534 to i64
  %t548 = sext i32 %a1.last.536 to i64
  %t549 = sub i64 %t548, %t547
  %t550 = add i64 %t549, 1
  %t551 = icmp sgt i64 %t547, %t548
  %t552 = select i1 %t551, i64 0, i64 %t550
  %t553 = sext i32 %a1.first.543 to i64
  %t554 = sext i32 %a1.last.545 to i64
  %t555 = sub i64 %t554, %t553
  %t556 = add i64 %t555, 1
  %t557 = icmp sgt i64 %t553, %t554
  %t558 = select i1 %t557, i64 0, i64 %t556
  %t559 = add i64 %t552, %t558
  %t560 = icmp eq i64 %t552, 0
  %t561 = select i1 %t560, i32 %a1.first.543, i32 %a1.first.534  ; result low (null-left → right's low)
  %t562 = sext i32 %t561 to i64
  %t563 = add i64 %t562, %t559
  %t564 = sub i64 %t563, 1  ; low + total_len - 1
  %t565 = sext i32 %a1.last.545 to i64
  %t566 = select i1 %t560, i64 %t565, i64 %t564  ; result high (null-left → right's high)
  %t567 = icmp ne i64 %t559, 0
  %t569 = sext i32 2147483647 to i64
  %t570 = icmp sgt i64 %t566, %t569
  %t571 = and i1 %t570, %t567  ; upper-bound check (non-null result)
  br i1 %t571, label %L242, label %L243, !prof !0
L242:
  br label %L207  ; catenation result upper bound exceeds index subtype
L243:
  %a.block.bytes.572 = add i64 %t559, 8  ; bounds and elements together
  %stack.now.573 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.574 = ptrtoint ptr %stack.now.573 to i64
  %frame.reaches.575 = sub i64 %stack.now.addr.574, %a.block.bytes.572  ; where this frame reaches
  %stack.floor.576 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.577 = icmp ugt i64 %frame.reaches.575, %stack.floor.576
  br i1 %stack.fits.577, label %L245, label %L244, !prof !1  ; stack extent probe
L244:
  call void @__ada_stack_check(i64 %a.block.bytes.572)  ; storage exhaustion check
  br label %L245
L245:
  %t578 = alloca i8, i64 %a.block.bytes.572, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t578)
  %a.data.579 = getelementptr i8, ptr %t578, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.579, ptr %a.data.537, i64 %t552, i1 false)
  %t580 = getelementptr i8, ptr %a.data.579, i64 %t552
  call void @llvm.memcpy.p0.p0.i64(ptr %t580, ptr %a.data.546, i64 %t558, i1 false)
  %t581 = trunc i64 %t566 to i32
  %a1.first.addr.582 = getelementptr inbounds i32, ptr %t578, i32 0
  store i32 %t561, ptr %a1.first.addr.582
  %a1.last.addr.583 = getelementptr inbounds i32, ptr %t578, i32 1
  store i32 %t581, ptr %a1.last.addr.583
  %fat.data.584 = insertvalue {ptr, ptr} undef, ptr %a.data.579, 0
  %fat.585 = insertvalue {ptr, ptr} %fat.data.584, ptr %t578, 1
  store {ptr, ptr} %fat.585, ptr %utf8_s12413  ; the object IS the result
  ; [sparrow-postgres.adb:195:7]
  ; VAR Keywords : {ptr, ptr}
  %t588 = load {ptr, ptr}, ptr %name_s12405
  %a.data.589 = extractvalue {ptr, ptr} %t588, 0
  %t587 = ptrtoint ptr %a.data.589 to i64  ; 'ADDRESS (array data)
  %t590 = getelementptr i64, ptr %t586, i32 0
  store i64 %t587, ptr %t590
  %t592 = load {ptr, ptr}, ptr %auth_s12407
  %a.data.593 = extractvalue {ptr, ptr} %t592, 0
  %t591 = ptrtoint ptr %a.data.593 to i64  ; 'ADDRESS (array data)
  %t594 = getelementptr i64, ptr %t586, i32 1
  store i64 %t591, ptr %t594
  %t596 = load {ptr, ptr}, ptr %database_s12411
  %a.data.597 = extractvalue {ptr, ptr} %t596, 0
  %t595 = ptrtoint ptr %a.data.597 to i64  ; 'ADDRESS (array data)
  %t598 = getelementptr i64, ptr %t586, i32 2
  store i64 %t595, ptr %t598
  %t600 = load {ptr, ptr}, ptr %encoding_s12412
  %a.data.601 = extractvalue {ptr, ptr} %t600, 0
  %t599 = ptrtoint ptr %a.data.601 to i64  ; 'ADDRESS (array data)
  %t602 = getelementptr i64, ptr %t586, i32 3
  store i64 %t599, ptr %t602
  %t604 = getelementptr i64, ptr %t586, i32 4
  store i64 0, ptr %t604
  %t606 = getelementptr i64, ptr %t586, i32 5
  store i64 0, ptr %t606
  %a1.first.addr.610 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.610
  %a1.last.addr.611 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 6, ptr %a1.last.addr.611
  %fat.data.612 = insertvalue {ptr, ptr} undef, ptr %t586, 0
  %fat.613 = insertvalue {ptr, ptr} %fat.data.612, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.613, ptr %keywords_s12414
  ; [sparrow-postgres.adb:197:7]
  ; VAR Values : {ptr, ptr}
  %t616 = load {ptr, ptr}, ptr %name_of_s12406
  %a.data.617 = extractvalue {ptr, ptr} %t616, 0
  %t615 = ptrtoint ptr %a.data.617 to i64  ; 'ADDRESS (array data)
  %t618 = getelementptr i64, ptr %t614, i32 0
  store i64 %t615, ptr %t618
  %t620 = load {ptr, ptr}, ptr %auth_of_s12408
  %a.data.621 = extractvalue {ptr, ptr} %t620, 0
  %t619 = ptrtoint ptr %a.data.621 to i64  ; 'ADDRESS (array data)
  %t622 = getelementptr i64, ptr %t614, i32 1
  store i64 %t619, ptr %t622
  %t624 = load {ptr, ptr}, ptr %url_text_s12404
  %a.data.625 = extractvalue {ptr, ptr} %t624, 0
  %t623 = ptrtoint ptr %a.data.625 to i64  ; 'ADDRESS (array data)
  %t626 = getelementptr i64, ptr %t614, i32 2
  store i64 %t623, ptr %t626
  %t628 = load {ptr, ptr}, ptr %utf8_s12413
  %a.data.629 = extractvalue {ptr, ptr} %t628, 0
  %t627 = ptrtoint ptr %a.data.629 to i64  ; 'ADDRESS (array data)
  %t630 = getelementptr i64, ptr %t614, i32 3
  store i64 %t627, ptr %t630
  %t632 = getelementptr i64, ptr %t614, i32 4
  store i64 0, ptr %t632
  %t634 = getelementptr i64, ptr %t614, i32 5
  store i64 0, ptr %t634
  %a1.first.addr.638 = getelementptr inbounds i32, ptr %a.bounds.slot.637, i32 0
  store i32 1, ptr %a1.first.addr.638
  %a1.last.addr.639 = getelementptr inbounds i32, ptr %a.bounds.slot.637, i32 1
  store i32 6, ptr %a1.last.addr.639
  %fat.data.640 = insertvalue {ptr, ptr} undef, ptr %t614, 0
  %fat.641 = insertvalue {ptr, ptr} %fat.data.640, ptr %a.bounds.slot.637, 1
  store {ptr, ptr} %fat.641, ptr %values_s12415
  ; [sparrow-postgres.adb:200:7]
  ; CALL Disconnect
  ; apply Disconnect (procedure)
  call void @sparrow__postgres__disconnect_s2757904373(ptr %this_s12402)
  ; [sparrow-postgres.adb:201:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Nul (function)
  %t643 = load {ptr, ptr}, ptr %url_s12403
  %t644 = call i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %t643)
  %t645 = icmp ne i8 %t644, 0
  br i1 %t645, label %L247, label %L248  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L247:
  ; [sparrow-postgres.adb:202:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t647 = getelementptr [30 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.648 = insertvalue {ptr, ptr} undef, ptr %t647, 0
  %fat.649 = insertvalue {ptr, ptr} %fat.data.648, ptr @.bnd26, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12402, {ptr, ptr} %fat.649)
  br label %L246
L248:
  br label %L246
  ; -- END IF
L246:
  ; [sparrow-postgres.adb:204:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Wants_System_Roots (function)
  %t650 = load {ptr, ptr}, ptr %url_text_s12404
  %t651 = call i8 @sparrow__postgres__wants_system_roots_s3862502820({ptr, ptr} %t650)
  %t652 = icmp ne i8 %t651, 0
  br i1 %t652, label %L250, label %L251  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L250:
  ; [sparrow-postgres.adb:205:10]
  ; ASSIGN indexed/slice :=
  %t653 = load {ptr, ptr}, ptr %keywords_s12414
  %a.data.654 = extractvalue {ptr, ptr} %t653, 0
  %a.bounds.655 = extractvalue {ptr, ptr} %t653, 1
  %a1.first.addr.656 = getelementptr inbounds i32, ptr %a.bounds.655, i32 0
  %a1.first.657 = load i32, ptr %a1.first.addr.656
  %a1.last.addr.658 = getelementptr inbounds i32, ptr %a.bounds.655, i32 1
  %a1.last.659 = load i32, ptr %a1.last.addr.658
  %t660 = add i32 0, 5
  %a.last = sext i32 %t660 to i64
  %t662 = sext i32 %a1.first.657 to i64
  %t663 = sext i32 %a1.last.659 to i64
  %index.offset = sub i64 %a.last, %t662  ; index - first
  %t665 = sub i64 %t663, %t662
  %t666 = add i64 %t665, 1
  %t667 = icmp slt i64 %t666, 1
  %index.room = select i1 %t667, i64 0, i64 %t666  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L252, label %L253, !prof !0
L252:
  br label %L207  ; index check failed
L253:
  %t670 = sext i32 %t660 to i64
  %t671 = sext i32 %a1.first.657 to i64
  %elt.offset = sub nsw i64 %t670, %t671  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i64, ptr %a.data.654, i64 %elt.offset  ; &A (I)
  %t675 = load {ptr, ptr}, ptr %roots_s12409
  %a.data.676 = extractvalue {ptr, ptr} %t675, 0
  %t674 = ptrtoint ptr %a.data.676 to i64  ; 'ADDRESS (array data)
  store i64 %t674, ptr %a.elt.addr  ; assignment
  ; [sparrow-postgres.adb:206:10]
  ; ASSIGN indexed/slice :=
  %t677 = load {ptr, ptr}, ptr %values_s12415
  %a.data.678 = extractvalue {ptr, ptr} %t677, 0
  %a.bounds.679 = extractvalue {ptr, ptr} %t677, 1
  %a1.first.addr.680 = getelementptr inbounds i32, ptr %a.bounds.679, i32 0
  %a1.first.681 = load i32, ptr %a1.first.addr.680
  %a1.last.addr.682 = getelementptr inbounds i32, ptr %a.bounds.679, i32 1
  %a1.last.683 = load i32, ptr %a1.last.addr.682
  %t684 = add i32 0, 5
  %a.last.685 = sext i32 %t684 to i64
  %t686 = sext i32 %a1.first.681 to i64
  %t687 = sext i32 %a1.last.683 to i64
  %index.offset.688 = sub i64 %a.last.685, %t686  ; index - first
  %t689 = sub i64 %t687, %t686
  %t690 = add i64 %t689, 1
  %t691 = icmp slt i64 %t690, 1
  %index.room.692 = select i1 %t691, i64 0, i64 %t690  ; the elements
  %index.outside.693 = icmp uge i64 %index.offset.688, %index.room.692
  br i1 %index.outside.693, label %L254, label %L255, !prof !0
L254:
  br label %L207  ; index check failed
L255:
  %t694 = sext i32 %t684 to i64
  %t695 = sext i32 %a1.first.681 to i64
  %elt.offset.696 = sub nsw i64 %t694, %t695  ; index - A'FIRST
  %a.elt.addr.697 = getelementptr inbounds i64, ptr %a.data.678, i64 %elt.offset.696  ; &A (I)
  %t699 = load {ptr, ptr}, ptr %roots_of_s12410
  %a.data.700 = extractvalue {ptr, ptr} %t699, 0
  %t698 = ptrtoint ptr %a.data.700 to i64  ; 'ADDRESS (array data)
  store i64 %t698, ptr %a.elt.addr.697  ; assignment
  br label %L249
L251:
  br label %L249
  ; -- END IF
L249:
  ; [sparrow-postgres.adb:208:7]
  ; ASSIGN .Handle :=
  %t702 = getelementptr i8, ptr %this_s12402, i64 0  ; field
  ; apply PQconnectdbParams (function)
  %t704 = load {ptr, ptr}, ptr %keywords_s12414
  %a.data.705 = extractvalue {ptr, ptr} %t704, 0
  %t703 = ptrtoint ptr %a.data.705 to i64  ; 'ADDRESS (array data)
  %t707 = load {ptr, ptr}, ptr %values_s12415
  %a.data.708 = extractvalue {ptr, ptr} %t707, 0
  %t706 = ptrtoint ptr %a.data.708 to i64  ; 'ADDRESS (array data)
  %t709 = add i32 0, 1
  %t710 = call i64 @sparrow__postgres__pqconnectdbparams_s3251094654(i64 %t703, i64 %t706, i32 %t709)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t710, ptr %t702  ; assignment
  ; [sparrow-postgres.adb:209:7]
  ; IF statement
  ; -- evaluate condition
  %t712 = getelementptr i8, ptr %this_s12402, i64 0  ; field
  %t713 = load i64, ptr %t712  ; .Handle
  %t715 = icmp eq i64 %t713, 0
  %t716 = zext i1 %t715 to i8
  %t717 = icmp ne i8 %t716, 0
  br i1 %t717, label %L257, label %L258  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L257:
  ; [sparrow-postgres.adb:210:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t719 = getelementptr [37 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.720 = insertvalue {ptr, ptr} undef, ptr %t719, 0
  %fat.721 = insertvalue {ptr, ptr} %fat.data.720, ptr @.bnd27, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12402, {ptr, ptr} %fat.721)
  br label %L256

  ; -- ELSIF #1
  ; [sparrow-postgres.adb:211:7]
L258:
  ; apply PQstatus (function)
  %t723 = getelementptr i8, ptr %this_s12402, i64 0  ; field
  %t724 = load i64, ptr %t723  ; .Handle
  %t725 = call i32 @sparrow__postgres__pqstatus_s2296585664(i64 %t724)
  %t727 = icmp ne i32 %t725, 0
  %t728 = zext i1 %t727 to i8
  %t729 = icmp ne i8 %t728, 0
  br i1 %t729, label %L259, label %L260  ; ELSIF cond
L259:
  ; [sparrow-postgres.adb:212:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.731 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.731, ptr %ss.mark.730
  ; [sparrow-postgres.adb:213:13]
  ; CONST Reason : {ptr, ptr}
  ; apply Trimmed (function)
  ; apply To_Ada (function)
  ; apply PQerrorMessage (function)
  %t733 = getelementptr i8, ptr %this_s12402, i64 0  ; field
  %t734 = load i64, ptr %t733  ; .Handle
  %t735 = call i64 @sparrow__postgres__pqerrormessage_s2657558939(i64 %t734)
  %t736 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t735)
  %t737 = call {ptr, ptr} @sparrow__postgres__trimmed_s2511072277({ptr, ptr} %t736)
  store {ptr, ptr} %t737, ptr %reason_s12416  ; the object IS the result
  ; [sparrow-postgres.adb:215:13]
  ; CALL PQfinish
  ; apply PQfinish (procedure)
  %t739 = getelementptr i8, ptr %this_s12402, i64 0  ; field
  %t740 = load i64, ptr %t739  ; .Handle
  call void @sparrow__postgres__pqfinish_s3976579171(i64 %t740)
  ; [sparrow-postgres.adb:216:13]
  ; ASSIGN .Handle :=
  %t742 = getelementptr i8, ptr %this_s12402, i64 0  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t742  ; assignment
  ; [sparrow-postgres.adb:217:13]
  ; CALL Fail
  ; apply Fail (procedure)
  %t745 = load {ptr, ptr}, ptr %reason_s12416
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12402, {ptr, ptr} %t745)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.730
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L256
L260:
  br label %L256
  ; -- END IF
L256:
  %ss.mark.held.747 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.747)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Disconnect
  ; [sparrow-postgres.adb:222:4]
; ============================================================
define void @sparrow__postgres__disconnect_s2757904373(ptr nonnull noalias dereferenceable(643) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L262, label %L261, !prof !1  ; stack extent probe
L261:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L262
L262:
  %this_s12417 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:223:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12417, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L264, label %L265  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L264:
  ; [sparrow-postgres.adb:224:10]
  ; CALL PQfinish
  ; apply PQfinish (procedure)
  %t13 = getelementptr i8, ptr %this_s12417, i64 0  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  call void @sparrow__postgres__pqfinish_s3976579171(i64 %t14)
  ; [sparrow-postgres.adb:225:10]
  ; ASSIGN .Handle :=
  %t16 = getelementptr i8, ptr %this_s12417, i64 0  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t16  ; assignment
  br label %L263
L265:
  br label %L263
  ; -- END IF
L263:
  ; [sparrow-postgres.adb:227:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t19 = getelementptr i8, ptr %this_s12417, i64 8  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t19)
  ; [sparrow-postgres.adb:228:7]
  ; ASSIGN .Overflowed :=
  %t21 = getelementptr i8, ptr %this_s12417, i64 8  ; field
  %t22 = getelementptr i8, ptr %t21, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t22  ; assignment
  ; [sparrow-postgres.adb:229:7]
  ; CALL Free
  ; apply Free (procedure)
  %t25 = getelementptr i8, ptr %this_s12417, i64 8  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t25)
  ; [sparrow-postgres.adb:230:7]
  ; CALL Free
  ; apply Free (procedure)
  %t27 = getelementptr i8, ptr %this_s12417, i64 29  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t27)
  ; [sparrow-postgres.adb:231:7]
  ; CALL Free
  ; apply Free (procedure)
  %t29 = getelementptr i8, ptr %this_s12417, i64 50  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat = load {ptr, ptr}, ptr %t29
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t32 = icmp eq ptr %a.data, null
  br i1 %t32, label %L266, label %L267
L267:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = sext i32 %a1.first to i64
  %t39 = sext i32 %a1.last to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = icmp slt i64 %t43, 0
  %t45 = select i1 %t44, i64 0, i64 %t43
  %t46 = mul i64 %t45, 8  ; * element size
  %t47 = add i64 %t46, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__postgres__field_array_access, ptr %a.bounds, i64 %t47)
  br label %L266
L266:
  store {ptr, ptr} zeroinitializer, ptr %t29
  ; [sparrow-postgres.adb:232:7]
  ; CALL Free
  ; apply Free (procedure)
  %t49 = getelementptr i8, ptr %this_s12417, i64 78  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.50 = load {ptr, ptr}, ptr %t49
  %a.data.51 = extractvalue {ptr, ptr} %fat.50, 0
  %t52 = icmp eq ptr %a.data.51, null
  br i1 %t52, label %L268, label %L269
L269:
  %a.bounds.53 = extractvalue {ptr, ptr} %fat.50, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t58 = sext i32 %a1.first.55 to i64
  %t59 = sext i32 %a1.last.57 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = icmp slt i64 %t63, 0
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = mul i64 %t65, 4  ; * element size
  %t67 = add i64 %t66, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__postgres__type_oid_array_access, ptr %a.bounds.53, i64 %t67)
  br label %L268
L268:
  store {ptr, ptr} zeroinitializer, ptr %t49
  ; [sparrow-postgres.adb:233:7]
  ; CALL Free
  ; apply Free (procedure)
  %t69 = getelementptr i8, ptr %this_s12417, i64 622  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t69)
  ; [sparrow-postgres.adb:234:7]
  ; ASSIGN .Field_Count :=
  %t71 = getelementptr i8, ptr %this_s12417, i64 66  ; field
  %t72 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t72, ptr %t71  ; assignment
  ; [sparrow-postgres.adb:235:7]
  ; ASSIGN .Bound_Count :=
  %t74 = getelementptr i8, ptr %this_s12417, i64 94  ; field
  %t75 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t75, ptr %t74  ; assignment
  ; [sparrow-postgres.adb:236:7]
  ; ASSIGN .Parameters_Missing :=
  %t77 = getelementptr i8, ptr %this_s12417, i64 74  ; field
  %t78 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t78, ptr %t77  ; assignment
  ; [sparrow-postgres.adb:237:7]
  ; ASSIGN .Elements_Missing :=
  %t80 = getelementptr i8, ptr %this_s12417, i64 102  ; field
  %t81 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t81, ptr %t80  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Require_Connection
  ; [sparrow-postgres.adb:240:4]
; ============================================================
define void @sparrow__postgres__require_connection_s2757904373(ptr nonnull noalias nocapture dereferenceable(643) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L271, label %L270, !prof !1  ; stack extent probe
L270:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L271
L271:
  %this_s12419 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:241:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12419, i64 0  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp eq i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L273, label %L274  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L273:
  ; [sparrow-postgres.adb:242:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t13 = getelementptr [13 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd28, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12419, {ptr, ptr} %fat)
  br label %L272
L274:
  br label %L272
  ; -- END IF
L272:
  ret void
}


; ============================================================
; FUNCTION Affected
  ; [sparrow-postgres.adb:247:4]
; ============================================================
define i32 @sparrow__postgres__affected_s3478564698(i64 %p0) {
entry:
  %result_s12421 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %text_s12422 = alloca {ptr, ptr}
  %value_s12423 = alloca i64
  %valid_s12424 = alloca i8, align 4
  %t12 = alloca i64  ; copy-in/copy-out temp
  %t15 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L276, label %L275, !prof !1  ; stack extent probe
L275:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L276
L276:
  store i64 %p0, ptr %result_s12421
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:248:7]
  ; CONST Text : {ptr, ptr}
  ; apply To_Ada (function)
  ; apply PQcmdTuples (function)
  %t7 = load i64, ptr %result_s12421
  %t8 = call i64 @sparrow__postgres__pqcmdtuples_s2657558939(i64 %t7)
  %t9 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t8)
  store {ptr, ptr} %t9, ptr %text_s12422  ; the object IS the result
  ; [sparrow-postgres.adb:249:7]
  ; VAR Value : i64
  ; [sparrow-postgres.adb:250:7]
  ; VAR Valid : i8
  ; [sparrow-postgres.adb:252:7]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  %t10 = load {ptr, ptr}, ptr %text_s12422
  %t13 = load i64, ptr %value_s12423
  store i64 %t13, ptr %t12  ; copy-in
  %t16 = load i8, ptr %valid_s12424
  store i8 %t16, ptr %t15  ; copy-in
  call void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %t10, ptr %t12, ptr %t15)
  %t17 = load i64, ptr %t12  ; copy-out
  store i64 %t17, ptr %value_s12423  ; OUT param copy-back
  %t18 = load i8, ptr %t15  ; copy-out
  %t21 = sext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 1
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L278, label %L277, !prof !1
L277:
  br label %L279
L279:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; bound check
  unreachable
L278:
  store i8 %t18, ptr %valid_s12424  ; OUT param copy-back
  ; [sparrow-postgres.adb:253:7]
  ; RETURN from Affected
  ; [sparrow-postgres.adb:253:15]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t26 = load i8, ptr %valid_s12424
  %t28 = icmp ne i8 %t26, 0
  %t29 = xor i1 %t28, 1
  %t27 = zext i1 %t29 to i8
  %t30 = icmp ne i8 %t27, 0
  br label %Lorelse_check283
Lorelse_check283:
  br i1 %t30, label %Lorelse_done282, label %Lorelse_right281
Lorelse_right281:
  %t31 = load i64, ptr %value_s12423
  %t32 = add i32 0, 0
  %t34 = sext i32 %t32 to i64
  %t33 = icmp slt i64 %t31, %t34
  %t35 = zext i1 %t33 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Lorelse_merge284
Lorelse_merge284:
  br label %Lorelse_done282
Lorelse_done282:
  %t37 = phi i1 [ true, %Lorelse_check283 ], [ %t36, %Lorelse_merge284 ]
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L285, label %L286  ; IF expression condition
L285:
  %t40 = add i32 0, 0
  br label %L287
L287:
  br label %L280
L286:
  ; -- condition of arm #2
  %t41 = load i64, ptr %value_s12423
  ; apply Long (type conversion)
  %t42 = add i32 0, 2147483647  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t43 = sext i32 %t42 to i64
  %t44 = icmp sgt i64 %t41, %t43
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L288, label %L289  ; IF expression condition
L288:
  %t47 = add i32 0, 2147483647  ; Last'LAST
  br label %L290
L290:
  br label %L280
L289:
  ; apply NATURAL (type conversion)
  %t48 = load i64, ptr %value_s12423
  %t51 = sext i32 0 to i64
  %t52 = sext i32 2147483647 to i64
  %t53 = icmp sge i64 %t48, %t51
  %t54 = icmp sle i64 %t48, %t52
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L292, label %L291, !prof !1
L291:
  br label %L279  ; bound check
L292:
  %t56 = trunc i64 %t48 to i32
  br label %L293
L293:
  br label %L280
L280:
  %t57 = phi i32 [ %t40, %L287 ], [ %t47, %L290 ], [ %t56, %L293 ]
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t57
}


; ============================================================
; PROCEDURE Describe
  ; [sparrow-postgres.adb:259:4]
; ============================================================
define void @sparrow__postgres__describe_s2252769884(ptr nonnull noalias nocapture dereferenceable(643) %p0, i64 %p1, ptr nonnull noalias nocapture dereferenceable(27) %p2) {
entry:
  %result_s12427 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %status_s12429 = alloca i32
  %t12 = alloca i1  ; membership choices
  %ss.mark.41 = alloca { ptr, i64, i64 }
  %state_s12430 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L295, label %L294, !prof !1  ; stack extent probe
L294:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L295
L295:
  %this_s12426 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %result_s12427
  %into_s12428 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:260:7]
  ; CONST Status : i32
  ; apply PQresultStatus (function)
  %t7 = load i64, ptr %result_s12427
  %t8 = call i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %t7)
  ; bound check omitted: the operands confine the value to int
  store i32 %t8, ptr %status_s12429
  ; [sparrow-postgres.adb:262:7]
  ; ASSIGN .Succeeded :=
  %t10 = getelementptr i8, ptr %into_s12428, i64 0  ; field
  %t11 = load i32, ptr %status_s12429
  store i1 true, ptr %t12
  %t14 = icmp eq i32 %t11, 0
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t12
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t12
  %t18 = load i1, ptr %t12
  br i1 %t18, label %L297, label %L296  ; try the next choice while none has matched
L297:
  %t20 = icmp eq i32 %t11, 1
  %t21 = xor i1 %t20, 1
  %t22 = load i1, ptr %t12
  %t23 = and i1 %t22, %t21
  store i1 %t23, ptr %t12
  %t24 = load i1, ptr %t12
  br i1 %t24, label %L298, label %L296  ; try the next choice while none has matched
L298:
  %t26 = icmp eq i32 %t11, 2
  %t27 = xor i1 %t26, 1
  %t28 = load i1, ptr %t12
  %t29 = and i1 %t28, %t27
  store i1 %t29, ptr %t12
  br label %L296
L296:
  %t30 = load i1, ptr %t12
  %t31 = xor i1 %t30, 1
  %t32 = zext i1 %t31 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t32, ptr %t10  ; assignment
  ; [sparrow-postgres.adb:263:7]
  ; IF statement
  ; -- evaluate condition
  %t34 = getelementptr i8, ptr %into_s12428, i64 0  ; field
  %t35 = load i8, ptr %t34  ; .Succeeded
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L300, label %L301  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L300:
  ; [sparrow-postgres.adb:264:10]
  ; ASSIGN .Affected_Rows :=
  %t38 = getelementptr i8, ptr %into_s12428, i64 18  ; field
  ; apply Affected (function)
  %t39 = load i64, ptr %result_s12427
  %t40 = call i32 @sparrow__postgres__affected_s3478564698(i64 %t39)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t40, ptr %t38  ; assignment
  br label %L299
L301:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:266:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.42 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.42, ptr %ss.mark.41
  ; [sparrow-postgres.adb:267:13]
  ; CONST State : {ptr, ptr}
  ; apply To_Ada (function)
  ; apply PQresultErrorField (function)
  %t43 = load i64, ptr %result_s12427
  %t45 = call i64 @sparrow__postgres__pqresulterrorfield_s3292390774(i64 %t43, i32 67)
  %t46 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t45)
  store {ptr, ptr} %t46, ptr %state_s12430  ; the object IS the result
  ; [sparrow-postgres.adb:269:13]
  ; IF statement
  ; -- evaluate condition
  %t48 = load {ptr, ptr}, ptr %state_s12430
  %a.bounds = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i64 0, 5  ; 'LENGTH (1)
  %t61 = icmp eq i64 %t59, %t60
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L303, label %L304  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L303:
  ; [sparrow-postgres.adb:270:16]
  ; ASSIGN .State :=
  %t65 = getelementptr i8, ptr %into_s12428, i64 1  ; field
  %t66 = load {ptr, ptr}, ptr %state_s12430
  %a.data = extractvalue {ptr, ptr} %t66, 0
  call void @llvm.memmove.p0.p0.i64(ptr %t65, ptr %a.data, i64 5, i1 false)
  br label %L302
L304:
  br label %L302
  ; -- END IF
L302:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.41
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-postgres.adb:273:10]
  ; IF statement
  ; -- evaluate condition
  %t70 = load i32, ptr %status_s12429
  %t72 = icmp eq i32 %t70, 7
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L306, label %L307  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L306:
  ; [sparrow-postgres.adb:274:13]
  ; CALL Remember
  ; apply Remember (procedure)
  ; apply To_Ada (function)
  ; apply PQresultErrorField (function)
  %t76 = load i64, ptr %result_s12427
  %t78 = call i64 @sparrow__postgres__pqresulterrorfield_s3292390774(i64 %t76, i32 77)
  %t79 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t78)
  call void @sparrow__postgres__remember_s2398935535(ptr %this_s12426, {ptr, ptr} %t79)
  br label %L305
L307:
  br label %L305
  ; -- END IF
L305:
  br label %L299
  ; -- END IF
L299:
  %ss.mark.held.80 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.80)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Check_Prepared
  ; [sparrow-postgres.adb:280:4]
; ============================================================
define void @sparrow__postgres__check_prepared_s3058311039(ptr nonnull noalias dereferenceable(643) %p0, i64 %p1, {ptr, ptr} %p2) {
entry:
  %result_s12433 = alloca i64
  %name_s12434 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %outcome_s12435 = alloca [27 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L309, label %L308, !prof !1  ; stack extent probe
L308:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L309
L309:
  %this_s12432 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %result_s12433
  store {ptr, ptr} %p2, ptr %name_s12434
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:281:7]
  ; VAR Outcome : ptr
  %t7 = getelementptr i8, ptr %outcome_s12435, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 27, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %outcome_s12435, i64 0
  %t10 = getelementptr i8, ptr %t8, i64 0  ; Succeeded default
  store i8 0, ptr %t10
  %t14 = sext i32 1 to i64
  %t15 = sext i32 5 to i64
  %t16 = sub i64 %t15, %t14
  %t17 = add i64 %t16, 1
  %t18 = icmp sgt i64 %t14, %t15
  %t19 = select i1 %t18, i64 0, i64 %t17
  %t22 = sext i32 1 to i64
  %t23 = sext i32 5 to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = sext i32 1 to i64
  %t29 = sext i32 5 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = sext i32 1 to i64
  %t35 = sext i32 5 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = icmp ne i64 %t33, 0
  %t41 = icmp ne i64 %t19, 0
  %t42 = or i1 %t40, %t41
  %t43 = icmp ne i64 %t27, %t39
  %t44 = and i1 %t43, %t42
  br i1 %t44, label %L310, label %L311, !prof !0
L310:
  br label %L312
L312:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; length check failed
  unreachable
L311:
  %t48 = icmp ne i32 1, 1
  br i1 %t48, label %L313, label %L314, !prof !0
L313:
  br label %L312  ; record component array default does not slide
L314:
  %t49 = getelementptr i8, ptr %t8, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t49, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t50 = add i32 0, 1
  %t53 = icmp sge i32 %t50, 1
  %t54 = icmp sle i32 %t50, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L316, label %L315, !prof !1
L315:
  br label %L312  ; bound check
L316:
  %t56 = getelementptr i8, ptr %t8, i64 6  ; First_Field default
  store i32 %t50, ptr %t56
  %t57 = add i32 0, 0
  %t60 = icmp sge i32 %t57, 0
  %t61 = icmp sle i32 %t57, 2147483647
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L318, label %L317, !prof !1
L317:
  br label %L312  ; bound check
L318:
  %t63 = getelementptr i8, ptr %t8, i64 10  ; Row_Count default
  store i32 %t57, ptr %t63
  %t64 = add i32 0, 0
  %t67 = icmp sge i32 %t64, 0
  %t68 = icmp sle i32 %t64, 2147483647
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L320, label %L319, !prof !1
L319:
  br label %L312  ; bound check
L320:
  %t70 = getelementptr i8, ptr %t8, i64 14  ; Column_Count default
  store i32 %t64, ptr %t70
  %t71 = add i32 0, 0
  %t74 = icmp sge i32 %t71, 0
  %t75 = icmp sle i32 %t71, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L322, label %L321, !prof !1
L321:
  br label %L312  ; bound check
L322:
  %t77 = getelementptr i8, ptr %t8, i64 18  ; Affected_Rows default
  store i32 %t71, ptr %t77
  %t78 = add i32 0, 0
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L324, label %L323, !prof !1
L323:
  br label %L312  ; bound check
L324:
  %t84 = getelementptr i8, ptr %t8, i64 22  ; First_Name default
  store i32 %t78, ptr %t84
  %t86 = getelementptr i8, ptr %t8, i64 26  ; As_Text default
  store i8 0, ptr %t86
  ; [sparrow-postgres.adb:283:7]
  ; IF statement
  ; -- evaluate condition
  %t89 = load i64, ptr %result_s12433
  %t91 = icmp eq i64 %t89, 0
  %t92 = zext i1 %t91 to i8
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L326, label %L327  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L326:
  ; [sparrow-postgres.adb:284:10]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t95 = getelementptr [8 x i8], ptr @.str19, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t95, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd29, 1
  %t98 = load {ptr, ptr}, ptr %name_s12434
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %a.data.110 = extractvalue {ptr, ptr} %t98, 0
  %t111 = sext i32 %a1.first to i64
  %t112 = sext i32 %a1.last to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = sext i32 %a1.first.107 to i64
  %t118 = sext i32 %a1.last.109 to i64
  %t119 = sub i64 %t118, %t117
  %t120 = add i64 %t119, 1
  %t121 = icmp sgt i64 %t117, %t118
  %t122 = select i1 %t121, i64 0, i64 %t120
  %t123 = add i64 %t116, %t122
  %t124 = icmp eq i64 %t116, 0
  %t125 = select i1 %t124, i32 %a1.first.107, i32 %a1.first  ; result low (null-left → right's low)
  %t126 = sext i32 %t125 to i64
  %t127 = add i64 %t126, %t123
  %t128 = sub i64 %t127, 1  ; low + total_len - 1
  %t129 = sext i32 %a1.last.109 to i64
  %t130 = select i1 %t124, i64 %t129, i64 %t128  ; result high (null-left → right's high)
  %t131 = icmp ne i64 %t123, 0
  %t133 = sext i32 2147483647 to i64
  %t134 = icmp sgt i64 %t130, %t133
  %t135 = and i1 %t134, %t131  ; upper-bound check (non-null result)
  br i1 %t135, label %L328, label %L329, !prof !0
L328:
  br label %L312  ; catenation result upper bound exceeds index subtype
L329:
  %a.block.bytes = add i64 %t123, 8  ; bounds and elements together
  %a.bounds.137 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.138 = getelementptr i8, ptr %a.bounds.137, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.138, ptr %a.data, i64 %t116, i1 false)
  %t139 = getelementptr i8, ptr %a.data.138, i64 %t116
  call void @llvm.memcpy.p0.p0.i64(ptr %t139, ptr %a.data.110, i64 %t122, i1 false)
  %t140 = trunc i64 %t130 to i32
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  store i32 %t125, ptr %a1.first.addr.141
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  store i32 %t140, ptr %a1.last.addr.142
  %fat.data.143 = insertvalue {ptr, ptr} undef, ptr %a.data.138, 0
  %fat.144 = insertvalue {ptr, ptr} %fat.data.143, ptr %a.bounds.137, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12432, {ptr, ptr} %fat.144)
  br label %L325
L327:
  br label %L325
  ; -- END IF
L325:
  ; [sparrow-postgres.adb:286:7]
  ; CALL Describe
  ; apply Describe (procedure)
  %t146 = load i64, ptr %result_s12433
  call void @sparrow__postgres__describe_s2252769884(ptr %this_s12432, i64 %t146, ptr %outcome_s12435)
  ; [sparrow-postgres.adb:287:7]
  ; CALL PQclear
  ; apply PQclear (procedure)
  %t148 = load i64, ptr %result_s12433
  call void @sparrow__postgres__pqclear_s3976579171(i64 %t148)
  ; [sparrow-postgres.adb:288:7]
  ; IF statement
  ; -- evaluate condition
  %t150 = getelementptr i8, ptr %outcome_s12435, i64 0  ; field
  %t151 = load i8, ptr %t150  ; .Succeeded
  %t153 = icmp ne i8 %t151, 0
  %t154 = xor i1 %t153, 1
  %t152 = zext i1 %t154 to i8
  %t155 = icmp ne i8 %t152, 0
  br i1 %t155, label %L331, label %L332  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L331:
  ; [sparrow-postgres.adb:289:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t157 = getelementptr [8 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.158 = insertvalue {ptr, ptr} undef, ptr %t157, 0
  %fat.159 = insertvalue {ptr, ptr} %fat.data.158, ptr @.bnd30, 1
  %t160 = load {ptr, ptr}, ptr %name_s12434
  %t161 = getelementptr [2 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.162 = insertvalue {ptr, ptr} undef, ptr %t161, 0
  %fat.163 = insertvalue {ptr, ptr} %fat.data.162, ptr @.bnd31, 1
  ; apply Last_Failure (function)
  %t165 = call {ptr, ptr} @sparrow__postgres__last_failure_s3270646737(ptr %this_s12432)
  %a.bounds.166 = extractvalue {ptr, ptr} %fat.159, 1
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.166, i32 0
  %a1.first.168 = load i32, ptr %a1.first.addr.167
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.166, i32 1
  %a1.last.170 = load i32, ptr %a1.last.addr.169
  %a.data.171 = extractvalue {ptr, ptr} %fat.159, 0
  %a.bounds.172 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.173 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  %a1.first.174 = load i32, ptr %a1.first.addr.173
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  %a1.last.176 = load i32, ptr %a1.last.addr.175
  %a.data.177 = extractvalue {ptr, ptr} %t160, 0
  %a.bounds.178 = extractvalue {ptr, ptr} %fat.163, 1
  %a1.first.addr.179 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  %a1.first.180 = load i32, ptr %a1.first.addr.179
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %a.data.183 = extractvalue {ptr, ptr} %fat.163, 0
  %a.bounds.184 = extractvalue {ptr, ptr} %t165, 1
  %a1.first.addr.185 = getelementptr inbounds i32, ptr %a.bounds.184, i32 0
  %a1.first.186 = load i32, ptr %a1.first.addr.185
  %a1.last.addr.187 = getelementptr inbounds i32, ptr %a.bounds.184, i32 1
  %a1.last.188 = load i32, ptr %a1.last.addr.187
  %a.data.189 = extractvalue {ptr, ptr} %t165, 0
  %t190 = sext i32 %a1.first.168 to i64
  %t191 = sext i32 %a1.last.170 to i64
  %t192 = sub i64 %t191, %t190
  %t193 = add i64 %t192, 1
  %t194 = icmp sgt i64 %t190, %t191
  %t195 = select i1 %t194, i64 0, i64 %t193
  %t196 = sext i32 %a1.first.174 to i64
  %t197 = sext i32 %a1.last.176 to i64
  %t198 = sub i64 %t197, %t196
  %t199 = add i64 %t198, 1
  %t200 = icmp sgt i64 %t196, %t197
  %t201 = select i1 %t200, i64 0, i64 %t199
  %t202 = add i64 %t195, %t201
  %t203 = sext i32 %a1.first.180 to i64
  %t204 = sext i32 %a1.last.182 to i64
  %t205 = sub i64 %t204, %t203
  %t206 = add i64 %t205, 1
  %t207 = icmp sgt i64 %t203, %t204
  %t208 = select i1 %t207, i64 0, i64 %t206
  %t209 = add i64 %t202, %t208
  %t210 = sext i32 %a1.first.186 to i64
  %t211 = sext i32 %a1.last.188 to i64
  %t212 = sub i64 %t211, %t210
  %t213 = add i64 %t212, 1
  %t214 = icmp sgt i64 %t210, %t211
  %t215 = select i1 %t214, i64 0, i64 %t213
  %t216 = add i64 %t209, %t215
  %t217 = icmp eq i64 %t195, 0
  %t218 = select i1 %t217, i32 %a1.first.174, i32 %a1.first.168  ; result low (null-left → right's low)
  %t219 = icmp eq i64 %t202, 0
  %t220 = select i1 %t219, i32 %a1.first.180, i32 %t218  ; result low (null-left → right's low)
  %t221 = icmp eq i64 %t209, 0
  %t222 = select i1 %t221, i32 %a1.first.186, i32 %t220  ; result low (null-left → right's low)
  %t223 = sext i32 %t222 to i64
  %t224 = add i64 %t223, %t216
  %t225 = sub i64 %t224, 1  ; low + total_len - 1
  %t226 = sext i32 %a1.last.188 to i64
  %t227 = select i1 %t221, i64 %t226, i64 %t225  ; result high (null-left → right's high)
  %t228 = icmp ne i64 %t216, 0
  %t230 = sext i32 2147483647 to i64
  %t231 = icmp sgt i64 %t227, %t230
  %t232 = and i1 %t231, %t228  ; upper-bound check (non-null result)
  br i1 %t232, label %L333, label %L334, !prof !0
L333:
  br label %L312  ; catenation result upper bound exceeds index subtype
L334:
  %a.block.bytes.233 = add i64 %t216, 8  ; bounds and elements together
  %a.bounds.234 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.233)
  %a.data.235 = getelementptr i8, ptr %a.bounds.234, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.235, ptr %a.data.171, i64 %t195, i1 false)
  %t236 = getelementptr i8, ptr %a.data.235, i64 %t195
  call void @llvm.memcpy.p0.p0.i64(ptr %t236, ptr %a.data.177, i64 %t201, i1 false)
  %t237 = add i64 %t195, %t201  ; past operand 2
  %t238 = getelementptr i8, ptr %a.data.235, i64 %t237
  call void @llvm.memcpy.p0.p0.i64(ptr %t238, ptr %a.data.183, i64 %t208, i1 false)
  %t239 = add i64 %t237, %t208  ; past operand 3
  %t240 = getelementptr i8, ptr %a.data.235, i64 %t239
  call void @llvm.memcpy.p0.p0.i64(ptr %t240, ptr %a.data.189, i64 %t215, i1 false)
  %t241 = trunc i64 %t227 to i32
  %a1.first.addr.242 = getelementptr inbounds i32, ptr %a.bounds.234, i32 0
  store i32 %t222, ptr %a1.first.addr.242
  %a1.last.addr.243 = getelementptr inbounds i32, ptr %a.bounds.234, i32 1
  store i32 %t241, ptr %a1.last.addr.243
  %fat.data.244 = insertvalue {ptr, ptr} undef, ptr %a.data.235, 0
  %fat.245 = insertvalue {ptr, ptr} %fat.data.244, ptr %a.bounds.234, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12432, {ptr, ptr} %fat.245)
  br label %L330
L332:
  br label %L330
  ; -- END IF
L330:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Prepare
  ; [sparrow-postgres.adb:293:4]
; ============================================================
define void @sparrow__postgres__prepare_s2780895088(ptr nonnull noalias dereferenceable(643) %p0, ptr nonnull readonly %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %name_s12438 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t24 = alloca i8
  %text_s12439 = alloca {ptr, ptr}
  %a.bounds.slot.102 = alloca [2 x i32]  ; bounds for 1 dims
  %t117 = alloca i8
  %types_s12440 = alloca {ptr, ptr}
  %t197 = alloca i32
  %a.bounds.slot.206 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.213 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.221 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.260 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.279 = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12441 = alloca i32  ; loop parameter
  %a.bounds.slot.422 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.472 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.487 = alloca { ptr, i64, i64 }
  %answer_s12442 = alloca i64
  %count_s12443 = alloca i32
  %a.bounds.slot.507 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.581 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.660 = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12444 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L336, label %L335, !prof !1  ; stack extent probe
L335:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L336
L336:
  %this_s12436 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %query_s12437 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:294:7]
  ; CONST Name : {ptr, ptr}
  %t8 = getelementptr i8, ptr %query_s12437, i64 12  ; field
  %t11 = getelementptr i8, ptr %query_s12437, i64 0  ; field
  %t12 = load i32, ptr %t11  ; .Name_Length
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t12, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.21
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 0, ptr %t24
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr @.bnd32, 1
  %a.bounds.27 = extractvalue {ptr, ptr} %fat.26, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %a.data.32 = extractvalue {ptr, ptr} %fat.26, 0
  %t33 = sext i32 %a1.first to i64
  %t34 = sext i32 %a1.last to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %t39 = sext i32 %a1.first.29 to i64
  %t40 = sext i32 %a1.last.31 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = add i64 %t38, %t44
  %t46 = icmp eq i64 %t38, 0
  %t47 = select i1 %t46, i32 %a1.first.29, i32 %a1.first  ; result low (null-left → right's low)
  %t48 = sext i32 %t47 to i64
  %t49 = add i64 %t48, %t45
  %t50 = sub i64 %t49, 1  ; low + total_len - 1
  %t51 = sext i32 %a1.last.31 to i64
  %t52 = select i1 %t46, i64 %t51, i64 %t50  ; result high (null-left → right's high)
  %t53 = icmp ne i64 %t45, 0
  %t55 = sext i32 2147483647 to i64
  %t56 = icmp sgt i64 %t52, %t55
  %t57 = and i1 %t56, %t53  ; upper-bound check (non-null result)
  br i1 %t57, label %L337, label %L338, !prof !0
L337:
  br label %L339
L339:
  %t58 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t58)  ; catenation result upper bound exceeds index subtype
  unreachable
L338:
  %a.block.bytes = add i64 %t45, 8  ; bounds and elements together
  %stack.now.60 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.61 = ptrtoint ptr %stack.now.60 to i64
  %frame.reaches = sub i64 %stack.now.addr.61, %a.block.bytes  ; where this frame reaches
  %stack.floor.63 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.64 = icmp ugt i64 %frame.reaches, %stack.floor.63
  br i1 %stack.fits.64, label %L341, label %L340, !prof !1  ; stack extent probe
L340:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L341
L341:
  %t65 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t65)
  %a.data.66 = getelementptr i8, ptr %t65, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.66, ptr %a.data, i64 %t38, i1 false)
  %t67 = getelementptr i8, ptr %a.data.66, i64 %t38
  call void @llvm.memcpy.p0.p0.i64(ptr %t67, ptr %a.data.32, i64 %t44, i1 false)
  %t68 = trunc i64 %t52 to i32
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %t65, i32 0
  store i32 %t47, ptr %a1.first.addr.69
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %t65, i32 1
  store i32 %t68, ptr %a1.last.addr.70
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %a.data.66, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr %t65, 1
  store {ptr, ptr} %fat.72, ptr %name_s12438  ; the object IS the result
  ; [sparrow-postgres.adb:295:7]
  ; CONST Text : {ptr, ptr}
  %t74 = getelementptr i8, ptr %query_s12437, i64 0
  %t75 = load i32, ptr %t74  ; instance discriminant
  %t76 = sext i32 %t75 to i64
  %t77 = getelementptr i8, ptr %query_s12437, i64 4
  %t78 = load i32, ptr %t77  ; instance discriminant
  %t79 = sext i32 %t78 to i64
  %t80 = getelementptr i8, ptr %query_s12437, i64 8
  %t81 = load i32, ptr %t80  ; instance discriminant
  %t82 = sext i32 %t81 to i64
  %t85 = add i64 0, 4
  %t87 = add i64 %t85, 4
  %t89 = add i64 %t87, 4
  %t92 = sext i64 1 to i128
  %t93 = sext i64 %t76 to i128
  %t94 = sub i128 %t93, %t92
  %t95 = add i128 %t94, 1
  %t96 = icmp sgt i128 %t92, %t93
  %t97 = select i1 %t96, i128 0, i128 %t95
  %t98 = trunc i128 %t97 to i64
  %t99 = mul i64 1, %t98
  %t100 = add i64 %t89, %t99
  %t101 = getelementptr i8, ptr %query_s12437, i64 %t100  ; placed field
  %t104 = getelementptr i8, ptr %query_s12437, i64 4  ; field
  %t105 = load i32, ptr %t104  ; .Text_Length
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.slot.102, i32 0
  store i32 1, ptr %a1.first.addr.106
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.slot.102, i32 1
  store i32 %t105, ptr %a1.last.addr.107
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr %a.bounds.slot.102, 1
  %a.bounds.111 = extractvalue {ptr, ptr} %fat.109, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first.113 = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.115 = load i32, ptr %a1.last.addr.114
  %a.data.116 = extractvalue {ptr, ptr} %fat.109, 0
  store i8 0, ptr %t117
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd33, 1
  %a.bounds.120 = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %a.data.125 = extractvalue {ptr, ptr} %fat.119, 0
  %t126 = sext i32 %a1.first.113 to i64
  %t127 = sext i32 %a1.last.115 to i64
  %t128 = sub i64 %t127, %t126
  %t129 = add i64 %t128, 1
  %t130 = icmp sgt i64 %t126, %t127
  %t131 = select i1 %t130, i64 0, i64 %t129
  %t132 = sext i32 %a1.first.122 to i64
  %t133 = sext i32 %a1.last.124 to i64
  %t134 = sub i64 %t133, %t132
  %t135 = add i64 %t134, 1
  %t136 = icmp sgt i64 %t132, %t133
  %t137 = select i1 %t136, i64 0, i64 %t135
  %t138 = add i64 %t131, %t137
  %t139 = icmp eq i64 %t131, 0
  %t140 = select i1 %t139, i32 %a1.first.122, i32 %a1.first.113  ; result low (null-left → right's low)
  %t141 = sext i32 %t140 to i64
  %t142 = add i64 %t141, %t138
  %t143 = sub i64 %t142, 1  ; low + total_len - 1
  %t144 = sext i32 %a1.last.124 to i64
  %t145 = select i1 %t139, i64 %t144, i64 %t143  ; result high (null-left → right's high)
  %t146 = icmp ne i64 %t138, 0
  %t148 = sext i32 2147483647 to i64
  %t149 = icmp sgt i64 %t145, %t148
  %t150 = and i1 %t149, %t146  ; upper-bound check (non-null result)
  br i1 %t150, label %L342, label %L343, !prof !0
L342:
  br label %L339  ; catenation result upper bound exceeds index subtype
L343:
  %a.block.bytes.151 = add i64 %t138, 8  ; bounds and elements together
  %stack.now.152 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.153 = ptrtoint ptr %stack.now.152 to i64
  %frame.reaches.154 = sub i64 %stack.now.addr.153, %a.block.bytes.151  ; where this frame reaches
  %stack.floor.155 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.156 = icmp ugt i64 %frame.reaches.154, %stack.floor.155
  br i1 %stack.fits.156, label %L345, label %L344, !prof !1  ; stack extent probe
L344:
  call void @__ada_stack_check(i64 %a.block.bytes.151)  ; storage exhaustion check
  br label %L345
L345:
  %t157 = alloca i8, i64 %a.block.bytes.151, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t157)
  %a.data.158 = getelementptr i8, ptr %t157, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.158, ptr %a.data.116, i64 %t131, i1 false)
  %t159 = getelementptr i8, ptr %a.data.158, i64 %t131
  call void @llvm.memcpy.p0.p0.i64(ptr %t159, ptr %a.data.125, i64 %t137, i1 false)
  %t160 = trunc i64 %t145 to i32
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %t157, i32 0
  store i32 %t140, ptr %a1.first.addr.161
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %t157, i32 1
  store i32 %t160, ptr %a1.last.addr.162
  %fat.data.163 = insertvalue {ptr, ptr} undef, ptr %a.data.158, 0
  %fat.164 = insertvalue {ptr, ptr} %fat.data.163, ptr %t157, 1
  store {ptr, ptr} %fat.164, ptr %text_s12439  ; the object IS the result
  ; [sparrow-postgres.adb:296:7]
  ; VAR Types : {ptr, ptr}
  %t166 = add i32 0, 1
  %t168 = getelementptr i8, ptr %query_s12437, i64 8  ; field
  %t169 = load i32, ptr %t168  ; .Parameter_Count
  %t170 = icmp sgt i32 %t166, %t169
  %t165 = select i1 %t170, i32 %t166, i32 %t169  ; 'MAX
  %t174 = icmp slt i32 1, 1
  %t175 = icmp sgt i32 %t165, 2147483647
  %t176 = or i1 %t174, %t175
  %t177 = icmp sle i32 1, %t165
  %t178 = and i1 %t176, %t177
  br i1 %t178, label %L346, label %L347, !prof !0
L346:
  br label %L339  ; index range not compatible with index subtype
L347:
  %t180 = sext i32 1 to i64
  %t181 = sext i32 %t165 to i64
  %t182 = sub i64 %t181, %t180
  %t183 = add i64 %t182, 1
  %t184 = icmp sgt i64 %t180, %t181
  %t185 = select i1 %t184, i64 0, i64 %t183
  %t186 = mul i64 %t185, 4
  %t187 = icmp slt i64 %t186, 0
  %t188 = select i1 %t187, i64 0, i64 %t186
  %t189 = icmp ugt i64 %t188, 2147483647
  br i1 %t189, label %L348, label %L349, !prof !0
L348:
  br label %L350
L350:
  %t190 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t190)  ; aggregate size exceeds INTEGER range
  unreachable
L349:
  %stack.now.191 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.192 = ptrtoint ptr %stack.now.191 to i64
  %frame.reaches.193 = sub i64 %stack.now.addr.192, %t188  ; where this frame reaches
  %stack.floor.194 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.195 = icmp ugt i64 %frame.reaches.193, %stack.floor.194
  br i1 %stack.fits.195, label %L352, label %L351, !prof !1  ; stack extent probe
L351:
  call void @__ada_stack_check(i64 %t188)  ; storage exhaustion check
  br label %L352
L352:
  %t196 = alloca i8, i64 %t188, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t196)
  %t198 = icmp sgt i32 1, %t165
  br i1 %t198, label %L356, label %L353, !prof !5  ; -> loop.exit / loop.init
L353:
  store i32 1, ptr %t197
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L354
L354:
  %t200 = load i32, ptr %t197
  %t201 = sub i32 %t200, 1
  %t202 = add i32 0, 0
  %t203 = getelementptr i32, ptr %t196, i32 %t201
  store i32 %t202, ptr %t203
  br label %L355
L355:
  %t204 = icmp eq i32 %t200, %t165
  br i1 %t204, label %L356, label %L357  ; -> loop.exit / loop.inc
L357:
  %t205 = add nsw i32 %t200, 1
  store i32 %t205, ptr %t197
  br label %L354
L356:
  %a1.first.addr.207 = getelementptr inbounds i32, ptr %a.bounds.slot.206, i32 0
  store i32 1, ptr %a1.first.addr.207
  %a1.last.addr.208 = getelementptr inbounds i32, ptr %a.bounds.slot.206, i32 1
  store i32 %t165, ptr %a1.last.addr.208
  %fat.data.209 = insertvalue {ptr, ptr} undef, ptr %t196, 0
  %fat.210 = insertvalue {ptr, ptr} %fat.data.209, ptr %a.bounds.slot.206, 1
  %a.data.211 = extractvalue {ptr, ptr} %fat.210, 0
  %a1.first.addr.214 = getelementptr inbounds i32, ptr %a.bounds.slot.213, i32 0
  store i32 1, ptr %a1.first.addr.214
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.slot.213, i32 1
  store i32 %t165, ptr %a1.last.addr.215
  %fat.data.216 = insertvalue {ptr, ptr} undef, ptr %a.data.211, 0
  %fat.217 = insertvalue {ptr, ptr} %fat.data.216, ptr %a.bounds.slot.213, 1
  store {ptr, ptr} %fat.217, ptr %types_s12440
  ; [sparrow-postgres.adb:298:7]
  ; CALL Require_Connection
  ; apply Require_Connection (procedure)
  call void @sparrow__postgres__require_connection_s2757904373(ptr %this_s12436)
  ; [sparrow-postgres.adb:299:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Nul (function)
  %t220 = getelementptr i8, ptr %query_s12437, i64 12  ; field
  %t223 = getelementptr i8, ptr %query_s12437, i64 0  ; field
  %t224 = load i32, ptr %t223  ; .Name_Length
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.slot.221, i32 0
  store i32 1, ptr %a1.first.addr.225
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.slot.221, i32 1
  store i32 %t224, ptr %a1.last.addr.226
  %fat.data.227 = insertvalue {ptr, ptr} undef, ptr %t220, 0
  %fat.228 = insertvalue {ptr, ptr} %fat.data.227, ptr %a.bounds.slot.221, 1
  %t229 = call i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %fat.228)
  %t230 = icmp ne i8 %t229, 0
  br label %Lorelse_check361
Lorelse_check361:
  br i1 %t230, label %Lorelse_done360, label %Lorelse_right359
Lorelse_right359:
  ; apply Has_Nul (function)
  %t232 = getelementptr i8, ptr %query_s12437, i64 0
  %t233 = load i32, ptr %t232  ; instance discriminant
  %t234 = sext i32 %t233 to i64
  %t235 = getelementptr i8, ptr %query_s12437, i64 4
  %t236 = load i32, ptr %t235  ; instance discriminant
  %t237 = sext i32 %t236 to i64
  %t238 = getelementptr i8, ptr %query_s12437, i64 8
  %t239 = load i32, ptr %t238  ; instance discriminant
  %t240 = sext i32 %t239 to i64
  %t243 = add i64 0, 4
  %t245 = add i64 %t243, 4
  %t247 = add i64 %t245, 4
  %t250 = sext i64 1 to i128
  %t251 = sext i64 %t234 to i128
  %t252 = sub i128 %t251, %t250
  %t253 = add i128 %t252, 1
  %t254 = icmp sgt i128 %t250, %t251
  %t255 = select i1 %t254, i128 0, i128 %t253
  %t256 = trunc i128 %t255 to i64
  %t257 = mul i64 1, %t256
  %t258 = add i64 %t247, %t257
  %t259 = getelementptr i8, ptr %query_s12437, i64 %t258  ; placed field
  %t262 = getelementptr i8, ptr %query_s12437, i64 4  ; field
  %t263 = load i32, ptr %t262  ; .Text_Length
  %a1.first.addr.264 = getelementptr inbounds i32, ptr %a.bounds.slot.260, i32 0
  store i32 1, ptr %a1.first.addr.264
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.slot.260, i32 1
  store i32 %t263, ptr %a1.last.addr.265
  %fat.data.266 = insertvalue {ptr, ptr} undef, ptr %t259, 0
  %fat.267 = insertvalue {ptr, ptr} %fat.data.266, ptr %a.bounds.slot.260, 1
  %t268 = call i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %fat.267)
  %t269 = icmp ne i8 %t268, 0
  br label %Lorelse_merge362
Lorelse_merge362:
  br label %Lorelse_done360
Lorelse_done360:
  %t270 = phi i1 [ true, %Lorelse_check361 ], [ %t269, %Lorelse_merge362 ]
  %t271 = zext i1 %t270 to i8
  %t272 = icmp ne i8 %t271, 0
  br i1 %t272, label %L363, label %L364  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L363:
  ; [sparrow-postgres.adb:300:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t274 = getelementptr [10 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.275 = insertvalue {ptr, ptr} undef, ptr %t274, 0
  %fat.276 = insertvalue {ptr, ptr} %fat.data.275, ptr @.bnd34, 1
  ; apply Clip (function)
  %t278 = getelementptr i8, ptr %query_s12437, i64 12  ; field
  %t281 = getelementptr i8, ptr %query_s12437, i64 0  ; field
  %t282 = load i32, ptr %t281  ; .Name_Length
  %a1.first.addr.283 = getelementptr inbounds i32, ptr %a.bounds.slot.279, i32 0
  store i32 1, ptr %a1.first.addr.283
  %a1.last.addr.284 = getelementptr inbounds i32, ptr %a.bounds.slot.279, i32 1
  store i32 %t282, ptr %a1.last.addr.284
  %fat.data.285 = insertvalue {ptr, ptr} undef, ptr %t278, 0
  %fat.286 = insertvalue {ptr, ptr} %fat.data.285, ptr %a.bounds.slot.279, 1
  %t287 = call {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %fat.286)
  %t288 = getelementptr [12 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.289 = insertvalue {ptr, ptr} undef, ptr %t288, 0
  %fat.290 = insertvalue {ptr, ptr} %fat.data.289, ptr @.bnd35, 1
  %a.bounds.291 = extractvalue {ptr, ptr} %fat.276, 1
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  %a1.first.293 = load i32, ptr %a1.first.addr.292
  %a1.last.addr.294 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  %a1.last.295 = load i32, ptr %a1.last.addr.294
  %a.data.296 = extractvalue {ptr, ptr} %fat.276, 0
  %a.bounds.297 = extractvalue {ptr, ptr} %t287, 1
  %a1.first.addr.298 = getelementptr inbounds i32, ptr %a.bounds.297, i32 0
  %a1.first.299 = load i32, ptr %a1.first.addr.298
  %a1.last.addr.300 = getelementptr inbounds i32, ptr %a.bounds.297, i32 1
  %a1.last.301 = load i32, ptr %a1.last.addr.300
  %a.data.302 = extractvalue {ptr, ptr} %t287, 0
  %a.bounds.303 = extractvalue {ptr, ptr} %fat.290, 1
  %a1.first.addr.304 = getelementptr inbounds i32, ptr %a.bounds.303, i32 0
  %a1.first.305 = load i32, ptr %a1.first.addr.304
  %a1.last.addr.306 = getelementptr inbounds i32, ptr %a.bounds.303, i32 1
  %a1.last.307 = load i32, ptr %a1.last.addr.306
  %a.data.308 = extractvalue {ptr, ptr} %fat.290, 0
  %t309 = sext i32 %a1.first.293 to i64
  %t310 = sext i32 %a1.last.295 to i64
  %t311 = sub i64 %t310, %t309
  %t312 = add i64 %t311, 1
  %t313 = icmp sgt i64 %t309, %t310
  %t314 = select i1 %t313, i64 0, i64 %t312
  %t315 = sext i32 %a1.first.299 to i64
  %t316 = sext i32 %a1.last.301 to i64
  %t317 = sub i64 %t316, %t315
  %t318 = add i64 %t317, 1
  %t319 = icmp sgt i64 %t315, %t316
  %t320 = select i1 %t319, i64 0, i64 %t318
  %t321 = add i64 %t314, %t320
  %t322 = sext i32 %a1.first.305 to i64
  %t323 = sext i32 %a1.last.307 to i64
  %t324 = sub i64 %t323, %t322
  %t325 = add i64 %t324, 1
  %t326 = icmp sgt i64 %t322, %t323
  %t327 = select i1 %t326, i64 0, i64 %t325
  %t328 = add i64 %t321, %t327
  %t329 = icmp eq i64 %t314, 0
  %t330 = select i1 %t329, i32 %a1.first.299, i32 %a1.first.293  ; result low (null-left → right's low)
  %t331 = icmp eq i64 %t321, 0
  %t332 = select i1 %t331, i32 %a1.first.305, i32 %t330  ; result low (null-left → right's low)
  %t333 = sext i32 %t332 to i64
  %t334 = add i64 %t333, %t328
  %t335 = sub i64 %t334, 1  ; low + total_len - 1
  %t336 = sext i32 %a1.last.307 to i64
  %t337 = select i1 %t331, i64 %t336, i64 %t335  ; result high (null-left → right's high)
  %t338 = icmp ne i64 %t328, 0
  %t340 = sext i32 2147483647 to i64
  %t341 = icmp sgt i64 %t337, %t340
  %t342 = and i1 %t341, %t338  ; upper-bound check (non-null result)
  br i1 %t342, label %L365, label %L366, !prof !0
L365:
  br label %L339  ; catenation result upper bound exceeds index subtype
L366:
  %a.block.bytes.343 = add i64 %t328, 8  ; bounds and elements together
  %a.bounds.344 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.343)
  %a.data.345 = getelementptr i8, ptr %a.bounds.344, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.345, ptr %a.data.296, i64 %t314, i1 false)
  %t346 = getelementptr i8, ptr %a.data.345, i64 %t314
  call void @llvm.memcpy.p0.p0.i64(ptr %t346, ptr %a.data.302, i64 %t320, i1 false)
  %t347 = add i64 %t314, %t320  ; past operand 2
  %t348 = getelementptr i8, ptr %a.data.345, i64 %t347
  call void @llvm.memcpy.p0.p0.i64(ptr %t348, ptr %a.data.308, i64 %t327, i1 false)
  %t349 = trunc i64 %t337 to i32
  %a1.first.addr.350 = getelementptr inbounds i32, ptr %a.bounds.344, i32 0
  store i32 %t332, ptr %a1.first.addr.350
  %a1.last.addr.351 = getelementptr inbounds i32, ptr %a.bounds.344, i32 1
  store i32 %t349, ptr %a1.last.addr.351
  %fat.data.352 = insertvalue {ptr, ptr} undef, ptr %a.data.345, 0
  %fat.353 = insertvalue {ptr, ptr} %fat.data.352, ptr %a.bounds.344, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12436, {ptr, ptr} %fat.353)
  br label %L358
L364:
  br label %L358
  ; -- END IF
L358:
  ; [sparrow-postgres.adb:302:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t354 = add i32 0, 1
  %t356 = getelementptr i8, ptr %query_s12437, i64 8  ; field
  %t357 = load i32, ptr %t356  ; .Parameter_Count
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t354, %t357
  br i1 %Index.range.null, label %L370, label %L367, !prof !5  ; -> loop.exit / loop.init
L367:
  store i32 %t354, ptr %index_s12441
  %iteration.mark.359 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L368
L368:
  %t360 = load i32, ptr %index_s12441
  ; [sparrow-postgres.adb:303:10]
  ; ASSIGN indexed/slice :=
  %t361 = load {ptr, ptr}, ptr %types_s12440
  %a.data.362 = extractvalue {ptr, ptr} %t361, 0
  %a.bounds.363 = extractvalue {ptr, ptr} %t361, 1
  %a1.first.addr.364 = getelementptr inbounds i32, ptr %a.bounds.363, i32 0
  %a1.first.365 = load i32, ptr %a1.first.addr.364
  %a1.last.addr.366 = getelementptr inbounds i32, ptr %a.bounds.363, i32 1
  %a1.last.367 = load i32, ptr %a1.last.addr.366
  %t368 = load i32, ptr %index_s12441, !range !9
  %a.last = sext i32 %t368 to i64
  %t370 = sext i32 %a1.first.365 to i64
  %t371 = sext i32 %a1.last.367 to i64
  %index.offset = sub i64 %a.last, %t370  ; index - first
  %t373 = sub i64 %t371, %t370
  %t374 = add i64 %t373, 1
  %t375 = icmp slt i64 %t374, 1
  %index.room = select i1 %t375, i64 0, i64 %t374  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L371, label %L372, !prof !0
L371:
  br label %L339  ; index check failed
L372:
  %t378 = sext i32 %t368 to i64
  %t379 = sext i32 %a1.first.365 to i64
  %elt.offset = sub nsw i64 %t378, %t379  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i32, ptr %a.data.362, i64 %elt.offset  ; &A (I)
  ; apply unsigned (type conversion)
  %t383 = getelementptr i8, ptr %query_s12437, i64 0
  %t384 = load i32, ptr %t383  ; instance discriminant
  %t385 = sext i32 %t384 to i64
  %t386 = getelementptr i8, ptr %query_s12437, i64 4
  %t387 = load i32, ptr %t386  ; instance discriminant
  %t388 = sext i32 %t387 to i64
  %t389 = getelementptr i8, ptr %query_s12437, i64 8
  %t390 = load i32, ptr %t389  ; instance discriminant
  %t391 = sext i32 %t390 to i64
  %t394 = add i64 0, 4
  %t396 = add i64 %t394, 4
  %t398 = add i64 %t396, 4
  %t401 = sext i64 1 to i128
  %t402 = sext i64 %t385 to i128
  %t403 = sub i128 %t402, %t401
  %t404 = add i128 %t403, 1
  %t405 = icmp sgt i128 %t401, %t402
  %t406 = select i1 %t405, i128 0, i128 %t404
  %t407 = trunc i128 %t406 to i64
  %t408 = mul i64 1, %t407
  %t409 = add i64 %t398, %t408
  %t412 = sext i64 1 to i128
  %t413 = sext i64 %t388 to i128
  %t414 = sub i128 %t413, %t412
  %t415 = add i128 %t414, 1
  %t416 = icmp sgt i128 %t412, %t413
  %t417 = select i1 %t416, i128 0, i128 %t415
  %t418 = trunc i128 %t417 to i64
  %t419 = mul i64 1, %t418
  %t420 = add i64 %t409, %t419
  %t421 = getelementptr i8, ptr %query_s12437, i64 %t420  ; placed field
  %t424 = getelementptr i8, ptr %query_s12437, i64 8  ; field
  %t425 = load i32, ptr %t424  ; .Parameter_Count
  %a1.first.addr.426 = getelementptr inbounds i32, ptr %a.bounds.slot.422, i32 0
  store i32 1, ptr %a1.first.addr.426
  %a1.last.addr.427 = getelementptr inbounds i32, ptr %a.bounds.slot.422, i32 1
  store i32 %t425, ptr %a1.last.addr.427
  %fat.data.428 = insertvalue {ptr, ptr} undef, ptr %t421, 0
  %fat.429 = insertvalue {ptr, ptr} %fat.data.428, ptr %a.bounds.slot.422, 1
  %a.data.430 = extractvalue {ptr, ptr} %fat.429, 0
  %a.bounds.431 = extractvalue {ptr, ptr} %fat.429, 1
  %a1.first.addr.432 = getelementptr inbounds i32, ptr %a.bounds.431, i32 0
  %a1.first.433 = load i32, ptr %a1.first.addr.432
  %a1.last.addr.434 = getelementptr inbounds i32, ptr %a.bounds.431, i32 1
  %a1.last.435 = load i32, ptr %a1.last.addr.434
  %t436 = load i32, ptr %index_s12441, !range !9
  %a.last.437 = sext i32 %t436 to i64
  %t438 = sext i32 %a1.first.433 to i64
  %t439 = sext i32 %a1.last.435 to i64
  %index.offset.440 = sub i64 %a.last.437, %t438  ; index - first
  %t441 = sub i64 %t439, %t438
  %t442 = add i64 %t441, 1
  %t443 = icmp slt i64 %t442, 1
  %index.room.444 = select i1 %t443, i64 0, i64 %t442  ; the elements
  %index.outside.445 = icmp uge i64 %index.offset.440, %index.room.444
  br i1 %index.outside.445, label %L373, label %L374, !prof !0
L373:
  br label %L339  ; index check failed
L374:
  %t446 = sext i32 %t436 to i64
  %t447 = sext i32 %a1.first.433 to i64
  %elt.offset.448 = sub nsw i64 %t446, %t447  ; index - A'FIRST
  %a.elt.addr.449 = getelementptr inbounds i32, ptr %a.data.430, i64 %elt.offset.448  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.449  ; A (I)
  ; bound check omitted: the operands confine the value to unsigned
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %a.elt, ptr %a.elt.addr  ; assignment
  br label %L369
L369:
  %Index.at.last = icmp eq i32 %t360, %t357
  br i1 %Index.at.last, label %L370, label %L375  ; -> loop.exit / loop.inc
L375:
  %t452 = add nsw i32 %t360, 1
  store i32 %t452, ptr %index_s12441
  br label %L368
L370:
  ; [sparrow-postgres.adb:305:7]
  ; CALL Check_Prepared
  ; apply Check_Prepared (procedure)
  ; apply PQprepare (function)
  %t455 = getelementptr i8, ptr %this_s12436, i64 0  ; field
  %t456 = load i64, ptr %t455  ; .Handle
  %t458 = load {ptr, ptr}, ptr %name_s12438
  %a.data.459 = extractvalue {ptr, ptr} %t458, 0
  %t457 = ptrtoint ptr %a.data.459 to i64  ; 'ADDRESS (array data)
  %t461 = load {ptr, ptr}, ptr %text_s12439
  %a.data.462 = extractvalue {ptr, ptr} %t461, 0
  %t460 = ptrtoint ptr %a.data.462 to i64  ; 'ADDRESS (array data)
  ; apply int (type conversion)
  %t464 = getelementptr i8, ptr %query_s12437, i64 8  ; field
  %t465 = load i32, ptr %t464  ; .Parameter_Count
  ; bound check omitted: the operands confine the value to int
  %t467 = load {ptr, ptr}, ptr %types_s12440
  %a.data.468 = extractvalue {ptr, ptr} %t467, 0
  %t466 = ptrtoint ptr %a.data.468 to i64  ; 'ADDRESS (array data)
  %t469 = call i64 @sparrow__postgres__pqprepare_s3583248820(i64 %t456, i64 %t457, i64 %t460, i32 %t465, i64 %t466)
  %t471 = getelementptr i8, ptr %query_s12437, i64 12  ; field
  %t474 = getelementptr i8, ptr %query_s12437, i64 0  ; field
  %t475 = load i32, ptr %t474  ; .Name_Length
  %a1.first.addr.476 = getelementptr inbounds i32, ptr %a.bounds.slot.472, i32 0
  store i32 1, ptr %a1.first.addr.476
  %a1.last.addr.477 = getelementptr inbounds i32, ptr %a.bounds.slot.472, i32 1
  store i32 %t475, ptr %a1.last.addr.477
  %fat.data.478 = insertvalue {ptr, ptr} undef, ptr %t471, 0
  %fat.479 = insertvalue {ptr, ptr} %fat.data.478, ptr %a.bounds.slot.472, 1
  call void @sparrow__postgres__check_prepared_s3058311039(ptr %this_s12436, i64 %t469, {ptr, ptr} %fat.479)
  ; [sparrow-postgres.adb:309:7]
  ; IF statement
  ; -- evaluate condition
  %t481 = getelementptr i8, ptr %query_s12437, i64 8  ; field
  %t482 = load i32, ptr %t481  ; .Parameter_Count
  %t483 = add i32 0, 0
  %t484 = icmp eq i32 %t482, %t483
  %t485 = zext i1 %t484 to i8
  %t486 = icmp ne i8 %t485, 0
  br i1 %t486, label %L377, label %L378  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L377:
  ; [sparrow-postgres.adb:312:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.488 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.488, ptr %ss.mark.487
  ; [sparrow-postgres.adb:313:13]
  ; CONST Answer : i64
  ; apply PQdescribePrepared (function)
  %t490 = getelementptr i8, ptr %this_s12436, i64 0  ; field
  %t491 = load i64, ptr %t490  ; .Handle
  %t493 = load {ptr, ptr}, ptr %name_s12438
  %a.data.494 = extractvalue {ptr, ptr} %t493, 0
  %t492 = ptrtoint ptr %a.data.494 to i64  ; 'ADDRESS (array data)
  %t495 = call i64 @sparrow__postgres__pqdescribeprepared_s3188122551(i64 %t491, i64 %t492)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t495, ptr %answer_s12442
  ; [sparrow-postgres.adb:314:13]
  ; VAR Count : i32
  ; [sparrow-postgres.adb:316:13]
  ; IF statement
  ; -- evaluate condition
  %t496 = load i64, ptr %answer_s12442
  %t498 = icmp eq i64 %t496, 0
  %t499 = zext i1 %t498 to i8
  %t500 = icmp ne i8 %t499, 0
  br i1 %t500, label %L380, label %L381  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L380:
  ; [sparrow-postgres.adb:317:16]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t502 = getelementptr [9 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.503 = insertvalue {ptr, ptr} undef, ptr %t502, 0
  %fat.504 = insertvalue {ptr, ptr} %fat.data.503, ptr @.bnd36, 1
  %t506 = getelementptr i8, ptr %query_s12437, i64 12  ; field
  %t509 = getelementptr i8, ptr %query_s12437, i64 0  ; field
  %t510 = load i32, ptr %t509  ; .Name_Length
  %a1.first.addr.511 = getelementptr inbounds i32, ptr %a.bounds.slot.507, i32 0
  store i32 1, ptr %a1.first.addr.511
  %a1.last.addr.512 = getelementptr inbounds i32, ptr %a.bounds.slot.507, i32 1
  store i32 %t510, ptr %a1.last.addr.512
  %fat.data.513 = insertvalue {ptr, ptr} undef, ptr %t506, 0
  %fat.514 = insertvalue {ptr, ptr} %fat.data.513, ptr %a.bounds.slot.507, 1
  %a.bounds.515 = extractvalue {ptr, ptr} %fat.504, 1
  %a1.first.addr.516 = getelementptr inbounds i32, ptr %a.bounds.515, i32 0
  %a1.first.517 = load i32, ptr %a1.first.addr.516
  %a1.last.addr.518 = getelementptr inbounds i32, ptr %a.bounds.515, i32 1
  %a1.last.519 = load i32, ptr %a1.last.addr.518
  %a.data.520 = extractvalue {ptr, ptr} %fat.504, 0
  %a.bounds.521 = extractvalue {ptr, ptr} %fat.514, 1
  %a1.first.addr.522 = getelementptr inbounds i32, ptr %a.bounds.521, i32 0
  %a1.first.523 = load i32, ptr %a1.first.addr.522
  %a1.last.addr.524 = getelementptr inbounds i32, ptr %a.bounds.521, i32 1
  %a1.last.525 = load i32, ptr %a1.last.addr.524
  %a.data.526 = extractvalue {ptr, ptr} %fat.514, 0
  %t527 = sext i32 %a1.first.517 to i64
  %t528 = sext i32 %a1.last.519 to i64
  %t529 = sub i64 %t528, %t527
  %t530 = add i64 %t529, 1
  %t531 = icmp sgt i64 %t527, %t528
  %t532 = select i1 %t531, i64 0, i64 %t530
  %t533 = sext i32 %a1.first.523 to i64
  %t534 = sext i32 %a1.last.525 to i64
  %t535 = sub i64 %t534, %t533
  %t536 = add i64 %t535, 1
  %t537 = icmp sgt i64 %t533, %t534
  %t538 = select i1 %t537, i64 0, i64 %t536
  %t539 = add i64 %t532, %t538
  %t540 = icmp eq i64 %t532, 0
  %t541 = select i1 %t540, i32 %a1.first.523, i32 %a1.first.517  ; result low (null-left → right's low)
  %t542 = sext i32 %t541 to i64
  %t543 = add i64 %t542, %t539
  %t544 = sub i64 %t543, 1  ; low + total_len - 1
  %t545 = sext i32 %a1.last.525 to i64
  %t546 = select i1 %t540, i64 %t545, i64 %t544  ; result high (null-left → right's high)
  %t547 = icmp ne i64 %t539, 0
  %t549 = sext i32 2147483647 to i64
  %t550 = icmp sgt i64 %t546, %t549
  %t551 = and i1 %t550, %t547  ; upper-bound check (non-null result)
  br i1 %t551, label %L382, label %L383, !prof !0
L382:
  br label %L339  ; catenation result upper bound exceeds index subtype
L383:
  %a.block.bytes.552 = add i64 %t539, 8  ; bounds and elements together
  %a.bounds.553 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.552)
  %a.data.554 = getelementptr i8, ptr %a.bounds.553, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.554, ptr %a.data.520, i64 %t532, i1 false)
  %t555 = getelementptr i8, ptr %a.data.554, i64 %t532
  call void @llvm.memcpy.p0.p0.i64(ptr %t555, ptr %a.data.526, i64 %t538, i1 false)
  %t556 = trunc i64 %t546 to i32
  %a1.first.addr.557 = getelementptr inbounds i32, ptr %a.bounds.553, i32 0
  store i32 %t541, ptr %a1.first.addr.557
  %a1.last.addr.558 = getelementptr inbounds i32, ptr %a.bounds.553, i32 1
  store i32 %t556, ptr %a1.last.addr.558
  %fat.data.559 = insertvalue {ptr, ptr} undef, ptr %a.data.554, 0
  %fat.560 = insertvalue {ptr, ptr} %fat.data.559, ptr %a.bounds.553, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12436, {ptr, ptr} %fat.560)
  br label %L379
L381:
  br label %L379
  ; -- END IF
L379:
  ; [sparrow-postgres.adb:319:13]
  ; ASSIGN Count :=
  ; apply NATURAL (type conversion)
  ; apply PQnparams (function)
  %t561 = load i64, ptr %answer_s12442
  %t562 = call i32 @sparrow__postgres__pqnparams_s2296585664(i64 %t561)
  %t565 = icmp sge i32 %t562, 0
  %t566 = icmp sle i32 %t562, 2147483647
  %t567 = and i1 %t565, %t566
  br i1 %t567, label %L385, label %L384, !prof !1
L384:
  br label %L339  ; bound check
L385:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t562, ptr %count_s12443  ; assignment
  ; [sparrow-postgres.adb:320:13]
  ; IF statement
  ; -- evaluate condition
  %t569 = load i32, ptr %count_s12443, !range !7
  %t570 = add i32 0, 65535  ; Last'LAST
  %t571 = icmp sgt i32 %t569, %t570
  %t572 = zext i1 %t571 to i8
  %t573 = icmp ne i8 %t572, 0
  br i1 %t573, label %L387, label %L388  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L387:
  ; [sparrow-postgres.adb:321:16]
  ; CALL PQclear
  ; apply PQclear (procedure)
  %t574 = load i64, ptr %answer_s12442
  call void @sparrow__postgres__pqclear_s3976579171(i64 %t574)
  ; [sparrow-postgres.adb:322:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t576 = getelementptr [10 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.577 = insertvalue {ptr, ptr} undef, ptr %t576, 0
  %fat.578 = insertvalue {ptr, ptr} %fat.data.577, ptr @.bnd37, 1
  ; apply Clip (function)
  %t580 = getelementptr i8, ptr %query_s12437, i64 12  ; field
  %t583 = getelementptr i8, ptr %query_s12437, i64 0  ; field
  %t584 = load i32, ptr %t583  ; .Name_Length
  %a1.first.addr.585 = getelementptr inbounds i32, ptr %a.bounds.slot.581, i32 0
  store i32 1, ptr %a1.first.addr.585
  %a1.last.addr.586 = getelementptr inbounds i32, ptr %a.bounds.slot.581, i32 1
  store i32 %t584, ptr %a1.last.addr.586
  %fat.data.587 = insertvalue {ptr, ptr} undef, ptr %t580, 0
  %fat.588 = insertvalue {ptr, ptr} %fat.data.587, ptr %a.bounds.slot.581, 1
  %t589 = call {ptr, ptr} @sparrow__postgres__clip_s2511072277({ptr, ptr} %fat.588)
  %t590 = getelementptr [24 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.591 = insertvalue {ptr, ptr} undef, ptr %t590, 0
  %fat.592 = insertvalue {ptr, ptr} %fat.data.591, ptr @.bnd38, 1
  %a.bounds.593 = extractvalue {ptr, ptr} %fat.578, 1
  %a1.first.addr.594 = getelementptr inbounds i32, ptr %a.bounds.593, i32 0
  %a1.first.595 = load i32, ptr %a1.first.addr.594
  %a1.last.addr.596 = getelementptr inbounds i32, ptr %a.bounds.593, i32 1
  %a1.last.597 = load i32, ptr %a1.last.addr.596
  %a.data.598 = extractvalue {ptr, ptr} %fat.578, 0
  %a.bounds.599 = extractvalue {ptr, ptr} %t589, 1
  %a1.first.addr.600 = getelementptr inbounds i32, ptr %a.bounds.599, i32 0
  %a1.first.601 = load i32, ptr %a1.first.addr.600
  %a1.last.addr.602 = getelementptr inbounds i32, ptr %a.bounds.599, i32 1
  %a1.last.603 = load i32, ptr %a1.last.addr.602
  %a.data.604 = extractvalue {ptr, ptr} %t589, 0
  %a.bounds.605 = extractvalue {ptr, ptr} %fat.592, 1
  %a1.first.addr.606 = getelementptr inbounds i32, ptr %a.bounds.605, i32 0
  %a1.first.607 = load i32, ptr %a1.first.addr.606
  %a1.last.addr.608 = getelementptr inbounds i32, ptr %a.bounds.605, i32 1
  %a1.last.609 = load i32, ptr %a1.last.addr.608
  %a.data.610 = extractvalue {ptr, ptr} %fat.592, 0
  %t611 = sext i32 %a1.first.595 to i64
  %t612 = sext i32 %a1.last.597 to i64
  %t613 = sub i64 %t612, %t611
  %t614 = add i64 %t613, 1
  %t615 = icmp sgt i64 %t611, %t612
  %t616 = select i1 %t615, i64 0, i64 %t614
  %t617 = sext i32 %a1.first.601 to i64
  %t618 = sext i32 %a1.last.603 to i64
  %t619 = sub i64 %t618, %t617
  %t620 = add i64 %t619, 1
  %t621 = icmp sgt i64 %t617, %t618
  %t622 = select i1 %t621, i64 0, i64 %t620
  %t623 = add i64 %t616, %t622
  %t624 = sext i32 %a1.first.607 to i64
  %t625 = sext i32 %a1.last.609 to i64
  %t626 = sub i64 %t625, %t624
  %t627 = add i64 %t626, 1
  %t628 = icmp sgt i64 %t624, %t625
  %t629 = select i1 %t628, i64 0, i64 %t627
  %t630 = add i64 %t623, %t629
  %t631 = icmp eq i64 %t616, 0
  %t632 = select i1 %t631, i32 %a1.first.601, i32 %a1.first.595  ; result low (null-left → right's low)
  %t633 = icmp eq i64 %t623, 0
  %t634 = select i1 %t633, i32 %a1.first.607, i32 %t632  ; result low (null-left → right's low)
  %t635 = sext i32 %t634 to i64
  %t636 = add i64 %t635, %t630
  %t637 = sub i64 %t636, 1  ; low + total_len - 1
  %t638 = sext i32 %a1.last.609 to i64
  %t639 = select i1 %t633, i64 %t638, i64 %t637  ; result high (null-left → right's high)
  %t640 = icmp ne i64 %t630, 0
  %t642 = sext i32 2147483647 to i64
  %t643 = icmp sgt i64 %t639, %t642
  %t644 = and i1 %t643, %t640  ; upper-bound check (non-null result)
  br i1 %t644, label %L389, label %L390, !prof !0
L389:
  br label %L339  ; catenation result upper bound exceeds index subtype
L390:
  %a.block.bytes.645 = add i64 %t630, 8  ; bounds and elements together
  %a.bounds.646 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.645)
  %a.data.647 = getelementptr i8, ptr %a.bounds.646, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.647, ptr %a.data.598, i64 %t616, i1 false)
  %t648 = getelementptr i8, ptr %a.data.647, i64 %t616
  call void @llvm.memcpy.p0.p0.i64(ptr %t648, ptr %a.data.604, i64 %t622, i1 false)
  %t649 = add i64 %t616, %t622  ; past operand 2
  %t650 = getelementptr i8, ptr %a.data.647, i64 %t649
  call void @llvm.memcpy.p0.p0.i64(ptr %t650, ptr %a.data.610, i64 %t629, i1 false)
  %t651 = trunc i64 %t639 to i32
  %a1.first.addr.652 = getelementptr inbounds i32, ptr %a.bounds.646, i32 0
  store i32 %t634, ptr %a1.first.addr.652
  %a1.last.addr.653 = getelementptr inbounds i32, ptr %a.bounds.646, i32 1
  store i32 %t651, ptr %a1.last.addr.653
  %fat.data.654 = insertvalue {ptr, ptr} undef, ptr %a.data.647, 0
  %fat.655 = insertvalue {ptr, ptr} %fat.data.654, ptr %a.bounds.646, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12436, {ptr, ptr} %fat.655)
  br label %L386
L388:
  br label %L386
  ; -- END IF
L386:
  ; [sparrow-postgres.adb:324:13]
  ; CALL Append
  ; apply Append (procedure)
  %t657 = getelementptr i8, ptr %this_s12436, i64 622  ; field
  %t659 = getelementptr i8, ptr %query_s12437, i64 12  ; field
  %t662 = getelementptr i8, ptr %query_s12437, i64 0  ; field
  %t663 = load i32, ptr %t662  ; .Name_Length
  %a1.first.addr.664 = getelementptr inbounds i32, ptr %a.bounds.slot.660, i32 0
  store i32 1, ptr %a1.first.addr.664
  %a1.last.addr.665 = getelementptr inbounds i32, ptr %a.bounds.slot.660, i32 1
  store i32 %t663, ptr %a1.last.addr.665
  %fat.data.666 = insertvalue {ptr, ptr} undef, ptr %t659, 0
  %fat.667 = insertvalue {ptr, ptr} %fat.data.666, ptr %a.bounds.slot.660, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t657, {ptr, ptr} %fat.667)
  ; [sparrow-postgres.adb:325:13]
  ; CALL Append
  ; apply Append (procedure)
  %t669 = getelementptr i8, ptr %this_s12436, i64 622  ; field
  %t673 = zext i8 0 to i32
  %t674 = icmp sge i32 %t673, 0
  %t675 = icmp sle i32 %t673, 255
  %t676 = and i1 %t674, %t675
  br i1 %t676, label %L392, label %L391, !prof !1
L391:
  br label %L339  ; bound check
L392:
  call void @sparrow__buffers__append_s2228589080(ptr %t669, i8 0)
  ; [sparrow-postgres.adb:326:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t678 = getelementptr i8, ptr %this_s12436, i64 622  ; field
  ; apply Unsigned_16 (type conversion)
  %t679 = load i32, ptr %count_s12443, !range !7
  %t682 = zext i16 0 to i32
  %t683 = zext i16 65535 to i32
  %t684 = icmp uge i32 %t679, %t682
  %t685 = icmp sge i32 %t679, 0
  %t686 = and i1 %t685, %t684
  %t687 = icmp ule i32 %t679, %t683
  %t688 = and i1 %t686, %t687
  br i1 %t688, label %L394, label %L393, !prof !1
L393:
  br label %L339  ; bound check
L394:
  %t689 = trunc i32 %t679 to i16
  call void @sparrow__buffers__append_big_endian_s4261311799(ptr %t678, i16 %t689)
  ; [sparrow-postgres.adb:327:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t690 = add i32 0, 0
  %t691 = load i32, ptr %count_s12443, !range !7
  %t692 = add i32 0, 1
  %t694 = sub nsw i32 %t691, %t692  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.695 = icmp sgt i32 %t690, %t694
  br i1 %Index.range.null.695, label %L398, label %L395, !prof !5  ; -> loop.exit / loop.init
L395:
  store i32 %t690, ptr %index_s12444
  %iteration.mark.696 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L396
L396:
  %t697 = load i32, ptr %index_s12444
  ; [sparrow-postgres.adb:328:16]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t699 = getelementptr i8, ptr %this_s12436, i64 622  ; field
  ; apply Unsigned_32 (type conversion)
  ; apply PQparamtype (function)
  %t700 = load i64, ptr %answer_s12442
  ; apply int (type conversion)
  %t701 = load i32, ptr %index_s12444, !range !7
  ; bound check omitted: the operands confine the value to int
  %t702 = call i32 @sparrow__postgres__pqparamtype_s2986381035(i64 %t700, i32 %t701)
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t699, i32 %t702)
  br label %L397
L397:
  %Index.at.last.703 = icmp eq i32 %t697, %t694
  br i1 %Index.at.last.703, label %L398, label %L399  ; -> loop.exit / loop.inc
L399:
  %t704 = add nsw i32 %t697, 1
  store i32 %t704, ptr %index_s12444
  br label %L396
L398:
  ; [sparrow-postgres.adb:330:13]
  ; CALL PQclear
  ; apply PQclear (procedure)
  %t705 = load i64, ptr %answer_s12442
  call void @sparrow__postgres__pqclear_s3976579171(i64 %t705)
  ; [sparrow-postgres.adb:331:13]
  ; IF statement
  ; -- evaluate condition
  %t707 = getelementptr i8, ptr %this_s12436, i64 622  ; field
  %t708 = getelementptr i8, ptr %t707, i64 20  ; field
  %t709 = load i8, ptr %t708  ; .Overflowed
  %t710 = icmp ne i8 %t709, 0
  br i1 %t710, label %L401, label %L402  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L401:
  ; [sparrow-postgres.adb:332:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t712 = getelementptr [28 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.713 = insertvalue {ptr, ptr} undef, ptr %t712, 0
  %fat.714 = insertvalue {ptr, ptr} %fat.data.713, ptr @.bnd39, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12436, {ptr, ptr} %fat.714)
  br label %L400
L402:
  br label %L400
  ; -- END IF
L400:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.487
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L376
L378:
  br label %L376
  ; -- END IF
L376:
  %ss.mark.held.716 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.716)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Described_Types
  ; [sparrow-postgres.adb:339:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__described_types_s3480300790(ptr nonnull readonly dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %name_s12447 = alloca {ptr, ptr}
  %data_s12448 = getelementptr i8, ptr %__frame_base, i64 0  ; Data in the activation record
  %position_s12449 = alloca i32
  %name_end_s12455 = alloca i32
  %count_s12456 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t144 = alloca i1  ; whether the elements agree
  %result_s12457 = alloca {ptr, ptr}
  %a.bounds.slot.176 = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12458 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L404, label %L403, !prof !1  ; stack extent probe
L403:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L404
L404:
  ; Frame for nested function access
  %this_s12446 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12447
  ; [sparrow-postgres.adb:340:7]
  ; CONST Data : {ptr, ptr}
  ; apply Content (function)
  %t6 = getelementptr i8, ptr %this_s12446, i64 622  ; field
  %t7 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t6)
  store {ptr, ptr} %t7, ptr %data_s12448  ; the object IS the result
  ; [sparrow-postgres.adb:341:7]
  ; VAR Position : i32
  %t8 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t8, ptr %position_s12449
  store i1 true, ptr @word_s12450.elab  ; Word body elaborated
  ; [sparrow-postgres.adb:352:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L405
  ; -- loop header (L405)
L405:
  ; -- WHILE condition
  %t10 = load i32, ptr %position_s12449, !range !10
  %t12 = load {ptr, ptr}, ptr %data_s12448
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = icmp sle i32 %t10, %a1.last
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L406, label %L407  ; WHILE cond -> body/exit
  ; -- loop body (L406)
L406:
  ; [sparrow-postgres.adb:353:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:354:13]
  ; VAR Name_End : i32
  %t19 = load i32, ptr %position_s12449, !range !10
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t19, ptr %name_end_s12455
  ; [sparrow-postgres.adb:355:13]
  ; VAR Count : i32
  ; [sparrow-postgres.adb:357:13]
  ; LOOP (anonymous)
  %iteration.mark.20 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L408
  ; -- loop header (L408)
L408:
  ; -- WHILE condition
  ; apply Data (symbol)
  %t21 = load {ptr, ptr}, ptr %data_s12448
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds.23 = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.23, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.23, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = load i32, ptr %name_end_s12455, !range !7
  %a.last = sext i32 %t28 to i64
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last.27 to i64
  %index.offset = sub i64 %a.last, %t30  ; index - first
  %t33 = sub i64 %t31, %t30
  %t34 = add i64 %t33, 1
  %t35 = icmp slt i64 %t34, 1
  %index.room = select i1 %t35, i64 0, i64 %t34  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L411, label %L412, !prof !0
L411:
  br label %L413
L413:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; index check failed
  unreachable
L412:
  %t39 = sext i32 %t28 to i64
  %t40 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t39, %t40  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t45 = icmp ne i8 %a.elt, 0
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L409, label %L410  ; WHILE cond -> body/exit
  ; -- loop body (L409)
L409:
  ; [sparrow-postgres.adb:358:16]
  ; ASSIGN Name_End :=
  %t48 = load i32, ptr %name_end_s12455, !range !7
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L414, label %L415, !prof !0
L414:
  br label %L413  ; arithmetic overflow
L415:
  %t57 = icmp sge i32 %t52, 0
  %t58 = icmp sle i32 %t52, 2147483647
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L417, label %L416, !prof !1
L416:
  br label %L413  ; bound check
L417:
  store i32 %t52, ptr %name_end_s12455  ; assignment
  ; -- back to loop header
  br label %L408
  ; -- END LOOP (L410)
L410:
  ; [sparrow-postgres.adb:360:13]
  ; ASSIGN Count :=
  ; apply NATURAL (type conversion)
  ; apply Word (function)
  %t60 = load i32, ptr %name_end_s12455, !range !7
  %t61 = add i32 0, 1
  %t63 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t60, i32 %t61)
  %t64 = extractvalue {i32, i1} %t63, 0
  %t65 = extractvalue {i32, i1} %t63, 1
  br i1 %t65, label %L418, label %L419, !prof !0
L418:
  br label %L413  ; arithmetic overflow
L419:
  %t68 = icmp sge i32 %t64, 1
  %t69 = icmp sle i32 %t64, 2147483647
  %t70 = and i1 %t68, %t69
  br i1 %t70, label %L421, label %L420, !prof !1
L420:
  br label %L413  ; bound check
L421:
  %t71 = add i32 0, 2
  %t74 = icmp sge i32 %t71, 1
  %t75 = icmp sle i32 %t71, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L423, label %L422, !prof !1
L422:
  br label %L413  ; bound check
L423:
  %t77 = call i32 @word_s12450(ptr %__frame_base, i32 %t64, i32 %t71)
  %t80 = zext i32 %t77 to i64
  %t81 = sext i32 0 to i64
  %t82 = sext i32 2147483647 to i64
  %t83 = icmp sge i64 %t80, %t81
  %t84 = icmp sle i64 %t80, %t82
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L425, label %L424, !prof !1
L424:
  br label %L413  ; bound check
L425:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t77, ptr %count_s12456  ; assignment
  ; [sparrow-postgres.adb:361:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t87 = load {ptr, ptr}, ptr %data_s12448
  %a.data.88 = extractvalue {ptr, ptr} %t87, 0
  %a.bounds.89 = extractvalue {ptr, ptr} %t87, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %t94 = load i32, ptr %position_s12449, !range !10
  %t95 = load i32, ptr %name_end_s12455, !range !7
  %t96 = add i32 0, 1
  %t98 = sub nsw i32 %t95, %t96  ; wrapping here is erroneous or impossible
  %t99 = icmp slt i32 %t94, %a1.first.91
  %t100 = icmp sgt i32 %t94, %a1.last.93
  %t101 = or i1 %t99, %t100
  %t102 = icmp slt i32 %t98, %a1.first.91
  %t103 = or i1 %t101, %t102
  %t104 = icmp sgt i32 %t98, %a1.last.93
  %t105 = or i1 %t103, %t104
  %t106 = icmp sle i32 %t94, %t98
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L427, label %L428, !prof !0
L427:
  br label %L413  ; slice bound outside array
L428:
  %t108 = sub i32 %t94, %a1.first.91
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.88, i32 %t108  ; &A (slice'FIRST)
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t94, ptr %a1.first.addr.111
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t98, ptr %a1.last.addr.112
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t115 = load {ptr, ptr}, ptr %name_s12447
  %a.bounds.116 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t121 = sext i32 %a1.first.118 to i64
  %t122 = sext i32 %a1.last.120 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %a.bounds.127 = extractvalue {ptr, ptr} %t115, 1
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 0
  %a1.first.129 = load i32, ptr %a1.first.addr.128
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.131 = load i32, ptr %a1.last.addr.130
  %t132 = sext i32 %a1.first.129 to i64
  %t133 = sext i32 %a1.last.131 to i64
  %t134 = sub i64 %t133, %t132
  %t135 = add i64 %t134, 1
  %t136 = icmp sgt i64 %t132, %t133
  %t137 = select i1 %t136, i64 0, i64 %t135
  %t138 = icmp eq i64 %t126, %t137
  %a.data.139 = extractvalue {ptr, ptr} %fat, 0
  %a.data.140 = extractvalue {ptr, ptr} %t115, 0
  %t141 = icmp eq i64 %t126, 0
  %t142 = icmp eq i64 %t137, 0
  %t143 = and i1 %t141, %t142
  store i1 %t138, ptr %t144
  br i1 %t138, label %L429, label %L430
L429:
  %t145 = call i32 @memcmp (ptr %a.data.139, ptr %a.data.140, i64 %t126)
  %t146 = icmp eq i32 %t145, 0
  store i1 %t146, ptr %t144
  br label %L430
L430:
  %t147 = load i1, ptr %t144
  %t148 = or i1 %t143, %t147
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L431, label %L432  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L431:
  ; [sparrow-postgres.adb:362:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:362:23]
  ; VAR Result : {ptr, ptr}
  %t151 = load i32, ptr %count_s12456, !range !7
  %t155 = icmp slt i32 1, 1
  %t156 = icmp sgt i32 %t151, 2147483647
  %t157 = or i1 %t155, %t156
  %t158 = icmp sle i32 1, %t151
  %t159 = and i1 %t157, %t158
  br i1 %t159, label %L433, label %L434, !prof !0
L433:
  br label %L413  ; index range not compatible with index subtype
L434:
  %t161 = sext i32 1 to i64
  %t162 = sext i32 %t151 to i64
  %t163 = sub i64 %t162, %t161
  %t164 = add i64 %t163, 1
  %t165 = icmp sgt i64 %t161, %t162
  %t166 = select i1 %t165, i64 0, i64 %t164
  %t167 = mul i64 %t166, 4
  %t168 = icmp ugt i64 %t167, 2147483647
  br i1 %t168, label %L435, label %L436, !prof !0
L435:
  br label %L437
L437:
  %t169 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t169)  ; array object size exceeds INTEGER range
  unreachable
L436:
  %stack.now.170 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.171 = ptrtoint ptr %stack.now.170 to i64
  %frame.reaches = sub i64 %stack.now.addr.171, %t167  ; where this frame reaches
  %stack.floor.173 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.174 = icmp ugt i64 %frame.reaches, %stack.floor.173
  br i1 %stack.fits.174, label %L439, label %L438, !prof !1  ; stack extent probe
L438:
  call void @__ada_stack_check(i64 %t167)  ; storage exhaustion check
  br label %L439
L439:
  %t175 = alloca i8, i64 %t167, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t175)
  %a1.first.addr.177 = getelementptr inbounds i32, ptr %a.bounds.slot.176, i32 0
  store i32 1, ptr %a1.first.addr.177
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %a.bounds.slot.176, i32 1
  store i32 %t151, ptr %a1.last.addr.178
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr %a.bounds.slot.176, 1
  store {ptr, ptr} %fat.180, ptr %result_s12457
  ; [sparrow-postgres.adb:363:19]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t181 = load {ptr, ptr}, ptr %result_s12457
  %a.bounds.182 = extractvalue {ptr, ptr} %t181, 1
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.182, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.182, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.184, %a1.last.186
  br i1 %Index.range.null, label %L443, label %L440, !prof !5  ; -> loop.exit / loop.init
L440:
  store i32 %a1.first.184, ptr %index_s12458
  %iteration.mark.188 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L441
L441:
  %t189 = load i32, ptr %index_s12458
  ; [sparrow-postgres.adb:364:22]
  ; ASSIGN indexed/slice :=
  %t190 = load {ptr, ptr}, ptr %result_s12457
  %a.data.191 = extractvalue {ptr, ptr} %t190, 0
  %a.bounds.192 = extractvalue {ptr, ptr} %t190, 1
  %a1.first.addr.193 = getelementptr inbounds i32, ptr %a.bounds.192, i32 0
  %a1.first.194 = load i32, ptr %a1.first.addr.193
  %a1.last.addr.195 = getelementptr inbounds i32, ptr %a.bounds.192, i32 1
  %a1.last.196 = load i32, ptr %a1.last.addr.195
  %t197 = load i32, ptr %index_s12458, !range !10
  %t198 = sext i32 %t197 to i64
  %t199 = sext i32 %a1.first.194 to i64
  %elt.offset.200 = sub nsw i64 %t198, %t199  ; index - A'FIRST
  %a.elt.addr.201 = getelementptr inbounds i32, ptr %a.data.191, i64 %elt.offset.200  ; &A (I)
  ; apply Type_Oid (type conversion)
  ; apply Word (function)
  %t202 = load i32, ptr %name_end_s12455, !range !7
  %t203 = add i32 0, 3
  %t205 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t202, i32 %t203)
  %t206 = extractvalue {i32, i1} %t205, 0
  %t207 = extractvalue {i32, i1} %t205, 1
  br i1 %t207, label %L444, label %L445, !prof !0
L444:
  br label %L413  ; arithmetic overflow
L445:
  %t208 = load i32, ptr %index_s12458, !range !10
  %t209 = add i32 0, 1
  %t211 = sub nsw i32 %t208, %t209  ; wrapping here is erroneous or impossible
  %t212 = add i32 0, 4
  %t214 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t211, i32 %t212)
  %t215 = extractvalue {i32, i1} %t214, 0
  %t216 = extractvalue {i32, i1} %t214, 1
  br i1 %t216, label %L446, label %L447, !prof !0
L446:
  br label %L413  ; arithmetic overflow
L447:
  %t218 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t206, i32 %t215)
  %t219 = extractvalue {i32, i1} %t218, 0
  %t220 = extractvalue {i32, i1} %t218, 1
  br i1 %t220, label %L448, label %L449, !prof !0
L448:
  br label %L413  ; arithmetic overflow
L449:
  %t223 = icmp sge i32 %t219, 1
  %t224 = icmp sle i32 %t219, 2147483647
  %t225 = and i1 %t223, %t224
  br i1 %t225, label %L451, label %L450, !prof !1
L450:
  br label %L413  ; bound check
L451:
  %t226 = add i32 0, 4
  %t229 = icmp sge i32 %t226, 1
  %t230 = icmp sle i32 %t226, 2147483647
  %t231 = and i1 %t229, %t230
  br i1 %t231, label %L453, label %L452, !prof !1
L452:
  br label %L413  ; bound check
L453:
  %t232 = call i32 @word_s12450(ptr %__frame_base, i32 %t219, i32 %t226)
  %t235 = icmp uge i32 %t232, 0
  %t236 = icmp ule i32 %t232, 4294967295
  %t237 = and i1 %t235, %t236
  br i1 %t237, label %L455, label %L454, !prof !1
L454:
  br label %L413  ; bound check
L455:
  ; bound check omitted: the operands confine the value to Type_Oid
  store i32 %t232, ptr %a.elt.addr.201  ; assignment
  br label %L442
L442:
  %Index.at.last = icmp eq i32 %t189, %a1.last.186
  br i1 %Index.at.last, label %L443, label %L456  ; -> loop.exit / loop.inc
L456:
  %t239 = add nsw i32 %t189, 1
  store i32 %t239, ptr %index_s12458
  br label %L441
L443:
  ; [sparrow-postgres.adb:362:16]
  ; RETURN from Described_Types
  %t240 = load {ptr, ptr}, ptr %result_s12457
  %a.data.241 = extractvalue {ptr, ptr} %t240, 0
  %a.bounds.242 = extractvalue {ptr, ptr} %t240, 1
  %a1.first.addr.243 = getelementptr inbounds i32, ptr %a.bounds.242, i32 0
  %a1.first.244 = load i32, ptr %a1.first.addr.243
  %a1.last.addr.245 = getelementptr inbounds i32, ptr %a.bounds.242, i32 1
  %a1.last.246 = load i32, ptr %a1.last.addr.245
  %t247 = sext i32 %a1.first.244 to i64
  %t248 = sext i32 %a1.last.246 to i64
  %t249 = sub i64 %t248, %t247
  %t250 = add i64 %t249, 1
  %t251 = icmp sgt i64 %t247, %t248
  %t252 = select i1 %t251, i64 0, i64 %t250
  %t253 = mul i64 %t252, 4
  %a.block.bytes = add i64 %t253, 8  ; bounds and elements together
  %a.bounds.255 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.256 = getelementptr i8, ptr %a.bounds.255, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.255, ptr %a.bounds.242, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.256, ptr %a.data.241, i64 %t253, i1 false)
  %fat.data.257 = insertvalue {ptr, ptr} undef, ptr %a.data.256, 0
  %fat.258 = insertvalue {ptr, ptr} %fat.data.257, ptr %a.bounds.255, 1
  ret {ptr, ptr} %fat.258
L432:
  br label %L426
  ; -- END IF
L426:
  ; [sparrow-postgres.adb:368:13]
  ; ASSIGN Position :=
  %t259 = load i32, ptr %name_end_s12455, !range !7
  %t260 = add i32 0, 3
  %t262 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t259, i32 %t260)
  %t263 = extractvalue {i32, i1} %t262, 0
  %t264 = extractvalue {i32, i1} %t262, 1
  br i1 %t264, label %L457, label %L458, !prof !0
L457:
  br label %L413  ; arithmetic overflow
L458:
  %t265 = load i32, ptr %count_s12456, !range !7
  %t266 = add i32 0, 4
  %t268 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t265, i32 %t266)
  %t269 = extractvalue {i32, i1} %t268, 0
  %t270 = extractvalue {i32, i1} %t268, 1
  br i1 %t270, label %L459, label %L460, !prof !0
L459:
  br label %L413  ; arithmetic overflow
L460:
  %t272 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t263, i32 %t269)
  %t273 = extractvalue {i32, i1} %t272, 0
  %t274 = extractvalue {i32, i1} %t272, 1
  br i1 %t274, label %L461, label %L462, !prof !0
L461:
  br label %L413  ; arithmetic overflow
L462:
  %t278 = icmp sge i32 %t273, 1
  %t279 = icmp sle i32 %t273, 2147483647
  %t280 = and i1 %t278, %t279
  br i1 %t280, label %L464, label %L463, !prof !1
L463:
  br label %L413  ; bound check
L464:
  store i32 %t273, ptr %position_s12449  ; assignment
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L405
  ; -- END LOOP (L407)
L407:
  ; [sparrow-postgres.adb:371:7]
  ; RETURN from Described_Types
  %fat.data.282 = insertvalue {ptr, ptr} undef, ptr @sparrow__postgres__no_parameters, 0
  %fat.283 = insertvalue {ptr, ptr} %fat.data.282, ptr @.bnd40, 1
  %a.data.284 = extractvalue {ptr, ptr} %fat.283, 0
  %a.bounds.285 = extractvalue {ptr, ptr} %fat.283, 1
  %a1.first.addr.286 = getelementptr inbounds i32, ptr %a.bounds.285, i32 0
  %a1.first.287 = load i32, ptr %a1.first.addr.286
  %a1.last.addr.288 = getelementptr inbounds i32, ptr %a.bounds.285, i32 1
  %a1.last.289 = load i32, ptr %a1.last.addr.288
  %t290 = sext i32 %a1.first.287 to i64
  %t291 = sext i32 %a1.last.289 to i64
  %t292 = sub i64 %t291, %t290
  %t293 = add i64 %t292, 1
  %t294 = icmp sgt i64 %t290, %t291
  %t295 = select i1 %t294, i64 0, i64 %t293
  %t296 = mul i64 %t295, 4
  %a.block.bytes.297 = add i64 %t296, 8  ; bounds and elements together
  %a.bounds.298 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.297)
  %a.data.299 = getelementptr i8, ptr %a.bounds.298, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.298, ptr %a.bounds.285, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.299, ptr %a.data.284, i64 %t296, i1 false)
  %fat.data.300 = insertvalue {ptr, ptr} undef, ptr %a.data.299, 0
  %fat.301 = insertvalue {ptr, ptr} %fat.data.300, ptr %a.bounds.298, 1
  ret {ptr, ptr} %fat.301
}


; ============================================================
; FUNCTION Word (nested)
  ; [sparrow-postgres.adb:343:7]
; ============================================================
define internal i32 @word_s12450(ptr %__parent_frame, i32 %p0, i32 %p1) {
entry:
  %at_position_s12451 = alloca i32
  %size_s12452 = alloca i32
  %result_s12453 = alloca i32
  %index_s12454 = alloca i32  ; loop parameter
  %__frame.data_s12448 = getelementptr i8, ptr %__parent_frame, i64 0
  store i32 %p0, ptr %at_position_s12451
  store i32 %p1, ptr %size_s12452
  ; [sparrow-postgres.adb:344:10]
  ; VAR Result : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t5, ptr %result_s12453
  ; [sparrow-postgres.adb:346:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t6 = load i32, ptr %at_position_s12451, !range !10
  %t7 = load i32, ptr %at_position_s12451, !range !10
  %t8 = load i32, ptr %size_s12452, !range !10
  %t10 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t7, i32 %t8)
  %t11 = extractvalue {i32, i1} %t10, 0
  %t12 = extractvalue {i32, i1} %t10, 1
  br i1 %t12, label %L467, label %L468, !prof !0
L467:
  br label %L469
L469:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; arithmetic overflow
  unreachable
L468:
  %t14 = add i32 0, 1
  %t16 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t11, i32 %t14)
  %t17 = extractvalue {i32, i1} %t16, 0
  %t18 = extractvalue {i32, i1} %t16, 1
  br i1 %t18, label %L470, label %L471, !prof !0
L470:
  br label %L469  ; arithmetic overflow
L471:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t6, %t17
  br i1 %Index.range.null, label %L475, label %L472, !prof !5  ; -> loop.exit / loop.init
L472:
  store i32 %t6, ptr %index_s12454
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L473
L473:
  %t21 = load i32, ptr %index_s12454
  ; [sparrow-postgres.adb:347:13]
  ; ASSIGN Result :=
  %t22 = load i32, ptr %result_s12453
  %t23 = add i32 0, 256
  %t25 = mul i32 %t22, %t23
  ; apply Data (symbol)
  %t27 = load {ptr, ptr}, ptr %__frame.data_s12448
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = load i32, ptr %index_s12454, !range !10
  %a.last = sext i32 %t34 to i64
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t36  ; index - first
  %t39 = sub i64 %t37, %t36
  %t40 = add i64 %t39, 1
  %t41 = icmp slt i64 %t40, 1
  %index.room = select i1 %t41, i64 0, i64 %t40  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L476, label %L477, !prof !0
L476:
  br label %L469  ; index check failed
L477:
  %t44 = sext i32 %t34 to i64
  %t45 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t44, %t45  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t49 = zext i8 %a.elt to i32
  %t51 = add i32 %t25, %t49
  store i32 %t51, ptr %result_s12453  ; assignment
  br label %L474
L474:
  %Index.at.last = icmp eq i32 %t21, %t17
  br i1 %Index.at.last, label %L475, label %L478  ; -> loop.exit / loop.inc
L478:
  %t54 = add nsw i32 %t21, 1
  store i32 %t54, ptr %index_s12454
  br label %L473
L475:
  ; [sparrow-postgres.adb:349:10]
  ; RETURN from Word
  %t55 = load i32, ptr %result_s12453
  ret i32 %t55
}


; ============================================================
; PROCEDURE Prepare
  ; [sparrow-postgres.adb:374:4]
; ============================================================
define void @sparrow__postgres__prepare_s3636318809(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %queries_s12460 = alloca {ptr, ptr}
  %query__component_s12461 = alloca ptr  ; the component this iteration names
  %t5 = alloca i64  ; which component the iteration is at
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L480, label %L479, !prof !1  ; stack extent probe
L479:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L480
L480:
  %this_s12459 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %queries_s12460
  ; [sparrow-postgres.adb:375:7]
  ; FOR Query OF  ... LOOP
  ; -- where the component Query names lives
  ; -- the array, evaluated once
  %t6 = load {ptr, ptr}, ptr %queries_s12460
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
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
  %Query.last = sub i64 %t18, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Query.none = icmp sle i64 %t18, 0
  br i1 %Query.none, label %L484, label %L481, !prof !5  ; -> loop.exit / loop.init
L481:
  store i64 0, ptr %t5
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L482
L482:
  %t23 = load i64, ptr %t5
  %a.elt.addr = getelementptr inbounds ptr, ptr %a.data, i64 %t23  ; &A (I)
  store ptr %a.elt.addr, ptr %query__component_s12461  ; the component this iteration names
  ; [sparrow-postgres.adb:376:10]
  ; IF statement
  ; -- evaluate condition
  %t26 = load ptr, ptr %query__component_s12461  ; renamed address
  %t25 = load ptr, ptr %t26
  %t27 = inttoptr i64 0 to ptr
  %t28 = icmp ne ptr %t25, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L486, label %L487  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L486:
  ; [sparrow-postgres.adb:377:13]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t33 = load ptr, ptr %query__component_s12461  ; renamed address
  %t32 = load ptr, ptr %t33
  %t35 = icmp eq ptr %t32, null
  br i1 %t35, label %L488, label %L489, !prof !0
L488:
  br label %L490
L490:
  %t36 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t36)  ; access check (null dereference)
  unreachable
L489:
  call void @sparrow__postgres__prepare_s2780895088(ptr %this_s12459, ptr %t32)
  br label %L485
L487:
  br label %L485
  ; -- END IF
L485:
  br label %L483
L483:
  %t37 = icmp eq i64 %t23, %Query.last
  br i1 %t37, label %L484, label %L491  ; -> loop.exit / loop.inc
L491:
  %t38 = add nsw i64 %t23, 1
  store i64 %t38, ptr %t5
  br label %L482
L484:
  ret void
}


; ============================================================
; PROCEDURE Run_Script
  ; [sparrow-postgres.adb:384:4]
; ============================================================
define void @sparrow__postgres__run_script_s4263024952(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(27) %p2) {
entry:
  %sql_s12465 = alloca {ptr, ptr}
  %text_s12467 = alloca {ptr, ptr}
  %t13 = alloca i8
  %answer_s12468 = alloca i64
  %t63 = alloca [27 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L493, label %L492, !prof !1  ; stack extent probe
L492:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L493
L493:
  %this_s12464 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %sql_s12465
  %result_s12466 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:385:7]
  ; CONST Text : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %sql_s12465
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t5, 0
  store i8 0, ptr %t13
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd41, 1
  %a.bounds.16 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %a.data.21 = extractvalue {ptr, ptr} %fat, 0
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = sext i32 %a1.first.18 to i64
  %t29 = sext i32 %a1.last.20 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = add i64 %t27, %t33
  %t35 = icmp eq i64 %t27, 0
  %t36 = select i1 %t35, i32 %a1.first.18, i32 %a1.first  ; result low (null-left → right's low)
  %t37 = sext i32 %t36 to i64
  %t38 = add i64 %t37, %t34
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = sext i32 %a1.last.20 to i64
  %t41 = select i1 %t35, i64 %t40, i64 %t39  ; result high (null-left → right's high)
  %t42 = icmp ne i64 %t34, 0
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sgt i64 %t41, %t44
  %t46 = and i1 %t45, %t42  ; upper-bound check (non-null result)
  br i1 %t46, label %L494, label %L495, !prof !0
L494:
  br label %L496
L496:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L495:
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %stack.now.49 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.50 = ptrtoint ptr %stack.now.49 to i64
  %frame.reaches = sub i64 %stack.now.addr.50, %a.block.bytes  ; where this frame reaches
  %stack.floor.52 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.53 = icmp ugt i64 %frame.reaches, %stack.floor.52
  br i1 %stack.fits.53, label %L498, label %L497, !prof !1  ; stack extent probe
L497:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L498
L498:
  %t54 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t54)
  %a.data.55 = getelementptr i8, ptr %t54, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.55, ptr %a.data, i64 %t27, i1 false)
  %t56 = getelementptr i8, ptr %a.data.55, i64 %t27
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data.21, i64 %t33, i1 false)
  %t57 = trunc i64 %t41 to i32
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %t54, i32 0
  store i32 %t36, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %t54, i32 1
  store i32 %t57, ptr %a1.last.addr.59
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %a.data.55, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr %t54, 1
  store {ptr, ptr} %fat.61, ptr %text_s12467  ; the object IS the result
  ; [sparrow-postgres.adb:386:7]
  ; VAR Answer : i64
  ; [sparrow-postgres.adb:388:7]
  ; ASSIGN Result :=
  %t64 = getelementptr i8, ptr %t63, i64 0  ; field
  store i8 0, ptr %t64
  %t66 = getelementptr i8, ptr %t63, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t66, ptr @sparrow__postgres__no_state, i64 5, i1 false)
  %t68 = getelementptr i8, ptr %t63, i64 6  ; field
  %t69 = add i32 0, 1
  %t72 = icmp sge i32 %t69, 1
  %t73 = icmp sle i32 %t69, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L500, label %L499, !prof !1
L499:
  br label %L496  ; bound check
L500:
  store i32 %t69, ptr %t68
  %t75 = getelementptr i8, ptr %t63, i64 10  ; field
  %t76 = add i32 0, 0
  %t79 = icmp sge i32 %t76, 0
  %t80 = icmp sle i32 %t76, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L502, label %L501, !prof !1
L501:
  br label %L496  ; bound check
L502:
  store i32 %t76, ptr %t75
  %t82 = getelementptr i8, ptr %t63, i64 14  ; field
  %t83 = add i32 0, 0
  %t86 = icmp sge i32 %t83, 0
  %t87 = icmp sle i32 %t83, 2147483647
  %t88 = and i1 %t86, %t87
  br i1 %t88, label %L504, label %L503, !prof !1
L503:
  br label %L496  ; bound check
L504:
  store i32 %t83, ptr %t82
  %t89 = getelementptr i8, ptr %t63, i64 18  ; field
  %t90 = add i32 0, 0
  %t93 = icmp sge i32 %t90, 0
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L506, label %L505, !prof !1
L505:
  br label %L496  ; bound check
L506:
  store i32 %t90, ptr %t89
  %t96 = getelementptr i8, ptr %t63, i64 22  ; field
  %t97 = add i32 0, 0
  %t100 = icmp sge i32 %t97, 0
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L508, label %L507, !prof !1
L507:
  br label %L496  ; bound check
L508:
  store i32 %t97, ptr %t96
  %t103 = getelementptr i8, ptr %t63, i64 26  ; field
  store i8 0, ptr %t103
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12466, ptr %t63, i64 27, i1 false)
  ; [sparrow-postgres.adb:389:7]
  ; CALL Require_Connection
  ; apply Require_Connection (procedure)
  call void @sparrow__postgres__require_connection_s2757904373(ptr %this_s12464)
  ; [sparrow-postgres.adb:390:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Nul (function)
  %t107 = load {ptr, ptr}, ptr %sql_s12465
  %t108 = call i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %t107)
  %t109 = icmp ne i8 %t108, 0
  br i1 %t109, label %L510, label %L511  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L510:
  ; [sparrow-postgres.adb:391:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t111 = getelementptr [22 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %t111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr @.bnd42, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12464, {ptr, ptr} %fat.113)
  br label %L509
L511:
  br label %L509
  ; -- END IF
L509:
  ; [sparrow-postgres.adb:393:7]
  ; ASSIGN Answer :=
  ; apply PQexec (function)
  %t115 = getelementptr i8, ptr %this_s12464, i64 0  ; field
  %t116 = load i64, ptr %t115  ; .Handle
  %t118 = load {ptr, ptr}, ptr %text_s12467
  %a.data.119 = extractvalue {ptr, ptr} %t118, 0
  %t117 = ptrtoint ptr %a.data.119 to i64  ; 'ADDRESS (array data)
  %t120 = call i64 @sparrow__postgres__pqexec_s3188122551(i64 %t116, i64 %t117)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t120, ptr %answer_s12468  ; assignment
  ; [sparrow-postgres.adb:394:7]
  ; IF statement
  ; -- evaluate condition
  %t122 = load i64, ptr %answer_s12468
  %t124 = icmp eq i64 %t122, 0
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br i1 %t126, label %L513, label %L514  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L513:
  ; [sparrow-postgres.adb:395:10]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t128 = getelementptr [10 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %t128, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr @.bnd43, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12464, {ptr, ptr} %fat.130)
  br label %L512
L514:
  br label %L512
  ; -- END IF
L512:
  ; [sparrow-postgres.adb:397:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t132 = getelementptr i8, ptr %this_s12464, i64 29  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t132)
  ; [sparrow-postgres.adb:398:7]
  ; ASSIGN .Field_Count :=
  %t134 = getelementptr i8, ptr %this_s12464, i64 66  ; field
  %t135 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t135, ptr %t134  ; assignment
  ; [sparrow-postgres.adb:399:7]
  ; CALL Describe
  ; apply Describe (procedure)
  %t137 = load i64, ptr %answer_s12468
  call void @sparrow__postgres__describe_s2252769884(ptr %this_s12464, i64 %t137, ptr %result_s12466)
  ; [sparrow-postgres.adb:400:7]
  ; IF statement
  ; -- evaluate condition
  ; apply PQresultStatus (function)
  %t139 = load i64, ptr %answer_s12468
  %t140 = call i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %t139)
  %t142 = icmp eq i32 %t140, 2
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br i1 %t144, label %L516, label %L517  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L516:
  ; [sparrow-postgres.adb:401:10]
  ; CALL Take_Rows
  ; apply Take_Rows (procedure)
  %t146 = load i64, ptr %answer_s12468
  call void @sparrow__postgres__take_rows_s2252769884(ptr %this_s12464, i64 %t146, ptr %result_s12466)
  br label %L515
L517:
  br label %L515
  ; -- END IF
L515:
  ; [sparrow-postgres.adb:403:7]
  ; ASSIGN .As_Text :=
  %t149 = getelementptr i8, ptr %result_s12466, i64 26  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t149  ; assignment
  ; [sparrow-postgres.adb:404:7]
  ; CALL PQclear
  ; apply PQclear (procedure)
  %t151 = load i64, ptr %answer_s12468
  call void @sparrow__postgres__pqclear_s3976579171(i64 %t151)
  ret void
}


; ============================================================
; PROCEDURE Unsendable
  ; [sparrow-postgres.adb:410:4]
; ============================================================
define void @sparrow__postgres__unsendable_s2757904373(ptr nonnull noalias nocapture dereferenceable(643) %p0) nounwind uwtable {
entry:
  %this_s12470 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:411:7]
  ; ASSIGN .Overflowed :=
  %t6 = getelementptr i8, ptr %this_s12470, i64 8  ; field
  %t7 = getelementptr i8, ptr %t6, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t7  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Bind
  ; [sparrow-postgres.adb:414:4]
; ============================================================
define void @sparrow__postgres__bind_s2780895088(ptr nonnull noalias dereferenceable(643) %p0, ptr nonnull readonly nocapture %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.40 = alloca { ptr, i64, i64 }
  %types_s12473 = alloca {ptr, ptr}
  %a.bounds.slot.52 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.101 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.130 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.344 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L521, label %L520, !prof !1  ; stack extent probe
L520:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L521
L521:
  %this_s12471 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %query_s12472 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:415:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12471, i64 74  ; field
  %t9 = load i32, ptr %t8  ; .Parameters_Missing
  %t10 = add i32 0, 0
  %t11 = icmp ne i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check525
Lorelse_check525:
  br i1 %t13, label %Lorelse_done524, label %Lorelse_right523
Lorelse_right523:
  %t15 = getelementptr i8, ptr %this_s12471, i64 102  ; field
  %t16 = load i32, ptr %t15  ; .Elements_Missing
  %t17 = add i32 0, 0
  %t18 = icmp ne i32 %t16, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br label %Lorelse_merge526
Lorelse_merge526:
  br label %Lorelse_done524
Lorelse_done524:
  %t21 = phi i1 [ true, %Lorelse_check525 ], [ %t20, %Lorelse_merge526 ]
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Lorelse_check529
Lorelse_check529:
  br i1 %t23, label %Lorelse_done528, label %Lorelse_right527
Lorelse_right527:
  ; apply Has_Nul (function)
  %t25 = getelementptr i8, ptr %query_s12472, i64 12  ; field
  %t28 = getelementptr i8, ptr %query_s12472, i64 0  ; field
  %t29 = load i32, ptr %t28  ; .Name_Length
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t29, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t34 = call i8 @sparrow__postgres__has_nul_s3862502820({ptr, ptr} %fat)
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_merge530
Lorelse_merge530:
  br label %Lorelse_done528
Lorelse_done528:
  %t36 = phi i1 [ true, %Lorelse_check529 ], [ %t35, %Lorelse_merge530 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L531, label %L532  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L531:
  ; [sparrow-postgres.adb:416:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12471)
  br label %L522
L532:
  br label %L522
  ; -- END IF
L522:
  ; [sparrow-postgres.adb:419:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.41 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.41, ptr %ss.mark.40
  ; [sparrow-postgres.adb:420:10]
  ; CONST Types : {ptr, ptr}
  ; [sparrow-postgres.adb:421:13]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t43 = getelementptr i8, ptr %query_s12472, i64 8  ; field
  %t44 = load i32, ptr %t43  ; .Parameter_Count
  %t45 = add i32 0, 0
  %t46 = icmp eq i32 %t44, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L534, label %L535  ; IF expression condition
L534:
  ; apply Described_Types (function)
  %t51 = getelementptr i8, ptr %query_s12472, i64 12  ; field
  %t54 = getelementptr i8, ptr %query_s12472, i64 0  ; field
  %t55 = load i32, ptr %t54  ; .Name_Length
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot.52, i32 0
  store i32 1, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot.52, i32 1
  store i32 %t55, ptr %a1.last.addr.57
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %a.bounds.slot.52, 1
  %t60 = call {ptr, ptr} @sparrow__postgres__described_types_s3480300790(ptr %this_s12471, {ptr, ptr} %fat.59)
  br label %L536
L536:
  br label %L533
L535:
  %t62 = getelementptr i8, ptr %query_s12472, i64 0
  %t63 = load i32, ptr %t62  ; instance discriminant
  %t64 = sext i32 %t63 to i64
  %t65 = getelementptr i8, ptr %query_s12472, i64 4
  %t66 = load i32, ptr %t65  ; instance discriminant
  %t67 = sext i32 %t66 to i64
  %t68 = getelementptr i8, ptr %query_s12472, i64 8
  %t69 = load i32, ptr %t68  ; instance discriminant
  %t70 = sext i32 %t69 to i64
  %t73 = add i64 0, 4
  %t75 = add i64 %t73, 4
  %t77 = add i64 %t75, 4
  %t80 = sext i64 1 to i128
  %t81 = sext i64 %t64 to i128
  %t82 = sub i128 %t81, %t80
  %t83 = add i128 %t82, 1
  %t84 = icmp sgt i128 %t80, %t81
  %t85 = select i1 %t84, i128 0, i128 %t83
  %t86 = trunc i128 %t85 to i64
  %t87 = mul i64 1, %t86
  %t88 = add i64 %t77, %t87
  %t91 = sext i64 1 to i128
  %t92 = sext i64 %t67 to i128
  %t93 = sub i128 %t92, %t91
  %t94 = add i128 %t93, 1
  %t95 = icmp sgt i128 %t91, %t92
  %t96 = select i1 %t95, i128 0, i128 %t94
  %t97 = trunc i128 %t96 to i64
  %t98 = mul i64 1, %t97
  %t99 = add i64 %t88, %t98
  %t100 = getelementptr i8, ptr %query_s12472, i64 %t99  ; placed field
  %t103 = getelementptr i8, ptr %query_s12472, i64 8  ; field
  %t104 = load i32, ptr %t103  ; .Parameter_Count
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.slot.101, i32 0
  store i32 1, ptr %a1.first.addr.105
  %a1.last.addr.106 = getelementptr inbounds i32, ptr %a.bounds.slot.101, i32 1
  store i32 %t104, ptr %a1.last.addr.106
  %fat.data.107 = insertvalue {ptr, ptr} undef, ptr %t100, 0
  %fat.108 = insertvalue {ptr, ptr} %fat.data.107, ptr %a.bounds.slot.101, 1
  br label %L537
L537:
  br label %L533
L533:
  %t109 = phi {ptr, ptr} [ %t60, %L536 ], [ %fat.108, %L537 ]
  %a.data = extractvalue {ptr, ptr} %t109, 0
  %a.bounds = extractvalue {ptr, ptr} %t109, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.114
  %t116 = sext i32 %a1.first to i64
  %t117 = sext i32 %a1.last to i64
  %t118 = sub i64 %t117, %t116
  %t119 = add i64 %t118, 1
  %t120 = icmp sgt i64 %t116, %t117
  %t121 = select i1 %t120, i64 0, i64 %t119
  %t122 = mul i64 %t121, 4  ; * element size
  %t123 = mul i64 %t121, 4  ; * element size
  %stack.now.124 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.125 = ptrtoint ptr %stack.now.124 to i64
  %frame.reaches = sub i64 %stack.now.addr.125, %t123  ; where this frame reaches
  %stack.floor.127 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.128 = icmp ugt i64 %frame.reaches, %stack.floor.127
  br i1 %stack.fits.128, label %L539, label %L538, !prof !1  ; stack extent probe
L538:
  call void @__ada_stack_check(i64 %t123)  ; storage exhaustion check
  br label %L539
L539:
  %t129 = alloca i8, i64 %t123, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t129)
  call void @llvm.memcpy.p0.p0.i64(ptr %t129, ptr %a.data, i64 %t122, i1 false)
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.slot.130, i32 0
  store i32 %a1.first, ptr %a1.first.addr.131
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.slot.130, i32 1
  store i32 %a1.last, ptr %a1.last.addr.132
  %fat.data.133 = insertvalue {ptr, ptr} undef, ptr %t129, 0
  %fat.134 = insertvalue {ptr, ptr} %fat.data.133, ptr %a.bounds.slot.130, 1
  store {ptr, ptr} %fat.134, ptr %types_s12473
  ; [sparrow-postgres.adb:423:10]
  ; IF statement
  ; -- evaluate condition
  %t136 = getelementptr i8, ptr %this_s12471, i64 78  ; field
  %t137 = load {ptr, ptr}, ptr %t136  ; .Bound_Types
  %t138 = inttoptr i64 0 to ptr
  %t140 = extractvalue {ptr, ptr} %t137, 0
  %t139 = icmp eq ptr %t140, %t138
  %t141 = zext i1 %t139 to i8
  %t142 = icmp ne i8 %t141, 0
  br label %Lorelse_check543
Lorelse_check543:
  br i1 %t142, label %Lorelse_done542, label %Lorelse_right541
Lorelse_right541:
  %t145 = getelementptr i8, ptr %this_s12471, i64 78  ; field
  %t146 = load {ptr, ptr}, ptr %t145  ; .Bound_Types
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %t148 = icmp eq ptr %a.data.147, null
  br i1 %t148, label %L544, label %L545, !prof !0
L544:
  br label %L546
L546:
  %t149 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t149)  ; access-to-object attribute prefix is null
  unreachable
L545:
  %a.bounds.150 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.150, i32 0
  %a1.first.152 = load i32, ptr %a1.first.addr.151
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.150, i32 1
  %a1.last.154 = load i32, ptr %a1.last.addr.153
  %t155 = sext i32 %a1.first.152 to i64
  %t156 = sext i32 %a1.last.154 to i64
  %t157 = sub i64 %t156, %t155
  %t158 = add i64 %t157, 1
  %t159 = icmp sgt i64 %t155, %t156
  %t160 = select i1 %t159, i64 0, i64 %t158
  %t162 = load {ptr, ptr}, ptr %types_s12473
  %a.bounds.163 = extractvalue {ptr, ptr} %t162, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = icmp slt i64 %t160, %t173
  %t175 = zext i1 %t174 to i8
  %t176 = icmp ne i8 %t175, 0
  br label %Lorelse_merge547
Lorelse_merge547:
  br label %Lorelse_done542
Lorelse_done542:
  %t177 = phi i1 [ true, %Lorelse_check543 ], [ %t176, %Lorelse_merge547 ]
  %t178 = zext i1 %t177 to i8
  %t179 = icmp ne i8 %t178, 0
  br i1 %t179, label %L548, label %L549  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L548:
  ; [sparrow-postgres.adb:424:13]
  ; CALL Free
  ; apply Free (procedure)
  %t181 = getelementptr i8, ptr %this_s12471, i64 78  ; field
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.182 = load {ptr, ptr}, ptr %t181
  %a.data.183 = extractvalue {ptr, ptr} %fat.182, 0
  %t184 = icmp eq ptr %a.data.183, null
  br i1 %t184, label %L550, label %L551
L551:
  %a.bounds.185 = extractvalue {ptr, ptr} %fat.182, 1
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.185, i32 0
  %a1.first.187 = load i32, ptr %a1.first.addr.186
  %a1.last.addr.188 = getelementptr inbounds i32, ptr %a.bounds.185, i32 1
  %a1.last.189 = load i32, ptr %a1.last.addr.188
  %t190 = sext i32 %a1.first.187 to i64
  %t191 = sext i32 %a1.last.189 to i64
  %t192 = sub i64 %t191, %t190
  %t193 = add i64 %t192, 1
  %t194 = icmp sgt i64 %t190, %t191
  %t195 = select i1 %t194, i64 0, i64 %t193
  %t196 = icmp slt i64 %t195, 0
  %t197 = select i1 %t196, i64 0, i64 %t195
  %t198 = mul i64 %t197, 4  ; * element size
  %t199 = add i64 %t198, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__postgres__type_oid_array_access, ptr %a.bounds.185, i64 %t199)
  br label %L550
L550:
  store {ptr, ptr} zeroinitializer, ptr %t181
  ; [sparrow-postgres.adb:425:13]
  ; ASSIGN .Bound_Types :=
  %t201 = getelementptr i8, ptr %this_s12471, i64 78  ; field
  %t204 = add i32 0, 16
  %t206 = load {ptr, ptr}, ptr %types_s12473
  %a.bounds.207 = extractvalue {ptr, ptr} %t206, 1
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.207, i32 0
  %a1.first.209 = load i32, ptr %a1.first.addr.208
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.207, i32 1
  %a1.last.211 = load i32, ptr %a1.last.addr.210
  %t212 = sext i32 %a1.first.209 to i64
  %t213 = sext i32 %a1.last.211 to i64
  %t214 = sub i64 %t213, %t212
  %t215 = add i64 %t214, 1
  %t216 = icmp sgt i64 %t212, %t213
  %t217 = select i1 %t216, i64 0, i64 %t215
  %t218 = trunc i64 %t217 to i32
  %t219 = icmp sgt i32 %t204, %t218
  %t203 = select i1 %t219, i32 %t204, i32 %t218  ; 'MAX
  %t220 = icmp sgt i32 1, %t203
  br i1 %t220, label %L552, label %L553
L553:
  %t223 = icmp sge i32 1, 1
  %t224 = icmp sle i32 1, 2147483647
  %t225 = and i1 %t223, %t224
  br i1 %t225, label %L555, label %L554, !prof !1
L554:
  br label %L546  ; bound check
L555:
  %t228 = icmp sge i32 %t203, 1
  %t229 = icmp sle i32 %t203, 2147483647
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L557, label %L556, !prof !1
L556:
  br label %L546  ; bound check
L557:
  br label %L552
L552:
  %t231 = sext i32 1 to i64
  %t232 = sext i32 %t203 to i64
  %t233 = sub i64 %t232, %t231
  %t234 = add i64 %t233, 1
  %t235 = icmp sgt i64 %t231, %t232
  %t236 = select i1 %t235, i64 0, i64 %t234
  %t237 = mul i64 %t236, 4  ; * element size
  %t238 = add i64 %t237, 8  ; the bounds lead the elements
  %t239 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__postgres__type_oid_array_access, i64 %t238)  ; collection pool
  %t240 = getelementptr i8, ptr %t239, i64 8  ; past the bounds
  %a1.first.addr.241 = getelementptr inbounds i32, ptr %t239, i32 0
  store i32 1, ptr %a1.first.addr.241
  %a1.last.addr.242 = getelementptr inbounds i32, ptr %t239, i32 1
  store i32 %t203, ptr %a1.last.addr.242
  %fat.data.243 = insertvalue {ptr, ptr} undef, ptr %t240, 0
  %fat.244 = insertvalue {ptr, ptr} %fat.data.243, ptr %t239, 1
  store {ptr, ptr} %fat.244, ptr %t201  ; assignment
  br label %L540
L549:
  br label %L540
  ; -- END IF
L540:
  ; [sparrow-postgres.adb:427:10]
  ; ASSIGN indexed/slice :=
  %t246 = getelementptr i8, ptr %this_s12471, i64 78  ; field
  %t247 = load {ptr, ptr}, ptr %t246  ; .Bound_Types
  %a.data.248 = extractvalue {ptr, ptr} %t247, 0
  %a.bounds.249 = extractvalue {ptr, ptr} %t247, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %t254 = icmp eq ptr %a.data.248, null
  br i1 %t254, label %L558, label %L559, !prof !0
L558:
  br label %L546  ; access check (null dereference)
L559:
  %t255 = add i32 0, 1
  %t257 = load {ptr, ptr}, ptr %types_s12473
  %a.bounds.258 = extractvalue {ptr, ptr} %t257, 1
  %a1.first.addr.259 = getelementptr inbounds i32, ptr %a.bounds.258, i32 0
  %a1.first.260 = load i32, ptr %a1.first.addr.259
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.258, i32 1
  %a1.last.262 = load i32, ptr %a1.last.addr.261
  %t263 = sext i32 %a1.first.260 to i64
  %t264 = sext i32 %a1.last.262 to i64
  %t265 = sub i64 %t264, %t263
  %t266 = add i64 %t265, 1
  %t267 = icmp sgt i64 %t263, %t264
  %t268 = select i1 %t267, i64 0, i64 %t266
  %t269 = sext i32 %t255 to i64
  %t270 = sext i32 %a1.first.251 to i64
  %t271 = sext i32 %a1.last.253 to i64
  %t272 = icmp slt i64 %t269, %t270
  %t273 = icmp sgt i64 %t269, %t271
  %t274 = or i1 %t272, %t273
  %t275 = icmp slt i64 %t268, %t270
  %t276 = or i1 %t274, %t275
  %t277 = icmp sgt i64 %t268, %t271
  %t278 = or i1 %t276, %t277
  %t279 = icmp sle i64 %t269, %t268
  %t280 = and i1 %t278, %t279
  br i1 %t280, label %L560, label %L561, !prof !0
L560:
  br label %L546  ; slice bound outside array
L561:
  %t281 = sub i64 %t269, %t270  ; slice start - array low
  %t282 = sext i64 %t269 to i128
  %t283 = sext i64 %t268 to i128
  %t284 = sub i128 %t283, %t282
  %t285 = add i128 %t284, 1
  %t286 = icmp sgt i128 %t282, %t283
  %t287 = select i1 %t286, i128 0, i128 %t285
  %t288 = trunc i128 %t287 to i64
  %t289 = load {ptr, ptr}, ptr %types_s12473
  %a.data.291 = extractvalue {ptr, ptr} %t289, 0
  %a.bounds.293 = extractvalue {ptr, ptr} %t289, 1
  %a1.first.addr.294 = getelementptr inbounds i32, ptr %a.bounds.293, i32 0
  %a1.first.295 = load i32, ptr %a1.first.addr.294
  %a1.last.addr.296 = getelementptr inbounds i32, ptr %a.bounds.293, i32 1
  %a1.last.297 = load i32, ptr %a1.last.addr.296
  %t298 = sext i32 %a1.first.295 to i64
  %t299 = sext i32 %a1.last.297 to i64
  %t300 = sub i64 %t299, %t298
  %t301 = add i64 %t300, 1
  %t302 = icmp sgt i64 %t298, %t299
  %t303 = select i1 %t302, i64 0, i64 %t301
  %t304 = icmp ne i64 %t303, %t288
  br i1 %t304, label %L562, label %L563, !prof !0
L562:
  br label %L546  ; length check failed
L563:
  %a.elt.addr = getelementptr inbounds [4 x i8], ptr %a.data.248, i64 %t281  ; &A (component)
  %a.elt.addr.306 = getelementptr inbounds [4 x i8], ptr %a.data.291, i64 0  ; &A (component)
  %t307 = mul i64 %t288, 4  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.306, i64 %t307, i1 false)
  ; [sparrow-postgres.adb:428:10]
  ; ASSIGN .Bound_Count :=
  %t309 = getelementptr i8, ptr %this_s12471, i64 94  ; field
  %t311 = load {ptr, ptr}, ptr %types_s12473
  %a.bounds.312 = extractvalue {ptr, ptr} %t311, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %t317 = sext i32 %a1.first.314 to i64
  %t318 = sext i32 %a1.last.316 to i64
  %t319 = sub i64 %t318, %t317
  %t320 = add i64 %t319, 1
  %t321 = icmp sgt i64 %t317, %t318
  %t322 = select i1 %t321, i64 0, i64 %t320
  %t325 = sext i32 0 to i64
  %t326 = sext i32 2147483647 to i64
  %t327 = icmp sge i64 %t322, %t325
  %t328 = icmp sle i64 %t322, %t326
  %t329 = and i1 %t327, %t328
  br i1 %t329, label %L565, label %L564, !prof !1
L564:
  br label %L546  ; bound check
L565:
  %t330 = trunc i64 %t322 to i32
  store i32 %t330, ptr %t309  ; assignment
  ; [sparrow-postgres.adb:430:10]
  ; CALL Append
  ; apply Append (procedure)
  %t332 = getelementptr i8, ptr %this_s12471, i64 8  ; field
  %t336 = zext i8 69 to i32
  %t337 = icmp sge i32 %t336, 0
  %t338 = icmp sle i32 %t336, 255
  %t339 = and i1 %t337, %t338
  br i1 %t339, label %L567, label %L566, !prof !1
L566:
  br label %L546  ; bound check
L567:
  call void @sparrow__buffers__append_s2228589080(ptr %t332, i8 69)
  ; [sparrow-postgres.adb:431:10]
  ; CALL Append
  ; apply Append (procedure)
  %t341 = getelementptr i8, ptr %this_s12471, i64 8  ; field
  %t343 = getelementptr i8, ptr %query_s12472, i64 12  ; field
  %t346 = getelementptr i8, ptr %query_s12472, i64 0  ; field
  %t347 = load i32, ptr %t346  ; .Name_Length
  %a1.first.addr.348 = getelementptr inbounds i32, ptr %a.bounds.slot.344, i32 0
  store i32 1, ptr %a1.first.addr.348
  %a1.last.addr.349 = getelementptr inbounds i32, ptr %a.bounds.slot.344, i32 1
  store i32 %t347, ptr %a1.last.addr.349
  %fat.data.350 = insertvalue {ptr, ptr} undef, ptr %t343, 0
  %fat.351 = insertvalue {ptr, ptr} %fat.data.350, ptr %a.bounds.slot.344, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t341, {ptr, ptr} %fat.351)
  ; [sparrow-postgres.adb:432:10]
  ; CALL Append
  ; apply Append (procedure)
  %t353 = getelementptr i8, ptr %this_s12471, i64 8  ; field
  %t357 = zext i8 0 to i32
  %t358 = icmp sge i32 %t357, 0
  %t359 = icmp sle i32 %t357, 255
  %t360 = and i1 %t358, %t359
  br i1 %t360, label %L569, label %L568, !prof !1
L568:
  br label %L546  ; bound check
L569:
  call void @sparrow__buffers__append_s2228589080(ptr %t353, i8 0)
  ; [sparrow-postgres.adb:433:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t362 = getelementptr i8, ptr %this_s12471, i64 8  ; field
  ; apply Unsigned_16 (type conversion)
  %t364 = load {ptr, ptr}, ptr %types_s12473
  %a.bounds.365 = extractvalue {ptr, ptr} %t364, 1
  %a1.first.addr.366 = getelementptr inbounds i32, ptr %a.bounds.365, i32 0
  %a1.first.367 = load i32, ptr %a1.first.addr.366
  %a1.last.addr.368 = getelementptr inbounds i32, ptr %a.bounds.365, i32 1
  %a1.last.369 = load i32, ptr %a1.last.addr.368
  %t370 = sext i32 %a1.first.367 to i64
  %t371 = sext i32 %a1.last.369 to i64
  %t372 = sub i64 %t371, %t370
  %t373 = add i64 %t372, 1
  %t374 = icmp sgt i64 %t370, %t371
  %t375 = select i1 %t374, i64 0, i64 %t373
  %t378 = zext i16 0 to i64
  %t379 = zext i16 65535 to i64
  %t380 = icmp uge i64 %t375, %t378
  %t381 = icmp sge i64 %t375, 0
  %t382 = and i1 %t381, %t380
  %t383 = icmp ule i64 %t375, %t379
  %t384 = and i1 %t382, %t383
  br i1 %t384, label %L571, label %L570, !prof !1
L570:
  br label %L546  ; bound check
L571:
  %t385 = trunc i64 %t375 to i16
  call void @sparrow__buffers__append_big_endian_s4261311799(ptr %t362, i16 %t385)
  ; [sparrow-postgres.adb:434:10]
  ; ASSIGN .Parameters_Missing :=
  %t387 = getelementptr i8, ptr %this_s12471, i64 74  ; field
  %t389 = load {ptr, ptr}, ptr %types_s12473
  %a.bounds.390 = extractvalue {ptr, ptr} %t389, 1
  %a1.first.addr.391 = getelementptr inbounds i32, ptr %a.bounds.390, i32 0
  %a1.first.392 = load i32, ptr %a1.first.addr.391
  %a1.last.addr.393 = getelementptr inbounds i32, ptr %a.bounds.390, i32 1
  %a1.last.394 = load i32, ptr %a1.last.addr.393
  %t395 = sext i32 %a1.first.392 to i64
  %t396 = sext i32 %a1.last.394 to i64
  %t397 = sub i64 %t396, %t395
  %t398 = add i64 %t397, 1
  %t399 = icmp sgt i64 %t395, %t396
  %t400 = select i1 %t399, i64 0, i64 %t398
  %t403 = sext i32 0 to i64
  %t404 = sext i32 2147483647 to i64
  %t405 = icmp sge i64 %t400, %t403
  %t406 = icmp sle i64 %t400, %t404
  %t407 = and i1 %t405, %t406
  br i1 %t407, label %L573, label %L572, !prof !1
L572:
  br label %L546  ; bound check
L573:
  %t408 = trunc i64 %t400 to i32
  store i32 %t408, ptr %t387  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.40
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.410 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.410)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Next_Type
  ; [sparrow-postgres.adb:439:4]
; ============================================================
define i32 @sparrow__postgres__next_type_s3867699958(ptr nonnull readonly nocapture dereferenceable(643) %p0) inlinehint {
entry:
  %this_s12475 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:440:7]
  ; RETURN from Next_Type
  ; [sparrow-postgres.adb:440:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s12475, i64 74  ; field
  %t7 = load i32, ptr %t6  ; .Parameters_Missing
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check579
Lorelse_check579:
  br i1 %t11, label %Lorelse_done578, label %Lorelse_right577
Lorelse_right577:
  %t13 = getelementptr i8, ptr %this_s12475, i64 74  ; field
  %t14 = load i32, ptr %t13  ; .Parameters_Missing
  %t16 = getelementptr i8, ptr %this_s12475, i64 94  ; field
  %t17 = load i32, ptr %t16  ; .Bound_Count
  %t18 = icmp sgt i32 %t14, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br label %Lorelse_merge580
Lorelse_merge580:
  br label %Lorelse_done578
Lorelse_done578:
  %t21 = phi i1 [ true, %Lorelse_check579 ], [ %t20, %Lorelse_merge580 ]
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L581, label %L582  ; IF expression condition
L581:
  %t24 = add i32 0, 0
  br label %L583
L583:
  br label %L576
L582:
  %t26 = getelementptr i8, ptr %this_s12475, i64 78  ; field
  %t27 = load {ptr, ptr}, ptr %t26  ; .Bound_Types
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t34 = icmp eq ptr %a.data, null
  br i1 %t34, label %L584, label %L585, !prof !0
L584:
  br label %L586
L586:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t35)  ; access check (null dereference)
  unreachable
L585:
  %t37 = getelementptr i8, ptr %this_s12475, i64 94  ; field
  %t38 = load i32, ptr %t37  ; .Bound_Count
  %t40 = getelementptr i8, ptr %this_s12475, i64 74  ; field
  %t41 = load i32, ptr %t40  ; .Parameters_Missing
  %t43 = sub nsw i32 %t38, %t41  ; wrapping here is erroneous or impossible
  %t44 = add i32 0, 1
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t43, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L587, label %L588, !prof !0
L587:
  br label %L586  ; arithmetic overflow
L588:
  %a.last = sext i32 %t47 to i64
  %t50 = sext i32 %a1.first to i64
  %t51 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t50  ; index - first
  %t53 = sub i64 %t51, %t50
  %t54 = add i64 %t53, 1
  %t55 = icmp slt i64 %t54, 1
  %index.room = select i1 %t55, i64 0, i64 %t54  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L589, label %L590, !prof !0
L589:
  br label %L586  ; index check failed
L590:
  %t58 = sext i32 %t47 to i64
  %t59 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t58, %t59  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i32, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  br label %L591
L591:
  br label %L576
L576:
  %t63 = phi i32 [ %t24, %L583 ], [ %a.elt, %L591 ]
  ret i32 %t63
}


; ============================================================
; PROCEDURE Added
  ; [sparrow-postgres.adb:444:4]
; ============================================================
define void @sparrow__postgres__added_s2757904373(ptr nonnull noalias nocapture dereferenceable(643) %p0) {
entry:
  %this_s12477 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:445:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12477, i64 74  ; field
  %t7 = load i32, ptr %t6  ; .Parameters_Missing
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check597
Lorelse_check597:
  br i1 %t11, label %Lorelse_done596, label %Lorelse_right595
Lorelse_right595:
  %t13 = getelementptr i8, ptr %this_s12477, i64 102  ; field
  %t14 = load i32, ptr %t13  ; .Elements_Missing
  %t15 = add i32 0, 0
  %t16 = icmp ne i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_merge598
Lorelse_merge598:
  br label %Lorelse_done596
Lorelse_done596:
  %t19 = phi i1 [ true, %Lorelse_check597 ], [ %t18, %Lorelse_merge598 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L599, label %L600  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L599:
  ; [sparrow-postgres.adb:446:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12477)
  br label %L594
L600:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:448:10]
  ; ASSIGN .Parameters_Missing :=
  %t24 = getelementptr i8, ptr %this_s12477, i64 74  ; field
  %t26 = getelementptr i8, ptr %this_s12477, i64 74  ; field
  %t27 = load i32, ptr %t26  ; .Parameters_Missing
  %t28 = add i32 0, 1
  %t30 = sub nsw i32 %t27, %t28  ; wrapping here is erroneous or impossible
  %t33 = icmp sge i32 %t30, 0
  %t34 = icmp sle i32 %t30, 2147483647
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L602, label %L601, !prof !1
L601:
  br label %L603
L603:
  %t36 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t36)  ; bound check
  unreachable
L602:
  store i32 %t30, ptr %t24  ; assignment
  br label %L594
  ; -- END IF
L594:
  ret void
}


; ============================================================
; PROCEDURE Append_Integer_Value
  ; [sparrow-postgres.adb:453:4]
; ============================================================
define void @sparrow__postgres__append_integer_value_s3163452271(ptr nonnull noalias dereferenceable(643) %p0, i32 %p1, i64 %p2) {
entry:
  %kind_s12480 = alloca i32
  %value_s12481 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L605, label %L604, !prof !1  ; stack extent probe
L604:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L605
L605:
  %this_s12479 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %kind_s12480
  store i64 %p2, ptr %value_s12481
  ; [sparrow-postgres.adb:454:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t5 = load i32, ptr %kind_s12480
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i32 %t5, label %L609 [ i32 21, label %L607 i32 23, label %L608 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L607)
L607:
  ; [sparrow-postgres.adb:456:13]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i64, ptr %value_s12481
  %t7 = add i32 0, 32768
  %t10 = sub nsw i32 0, %t7  ; wrapping here is erroneous or impossible
  %t11 = add i32 0, 32767
  %t12 = sext i32 %t10 to i64
  %t13 = sext i32 %t11 to i64
  %t14 = icmp sge i64 %t6, %t12
  %t15 = icmp sle i64 %t6, %t13
  %t16 = and i1 %t14, %t15
  %t17 = xor i1 %t16, 1
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L611, label %L612  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L611:
  ; [sparrow-postgres.adb:457:16]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12479)
  br label %L610
L612:
  br label %L610
  ; -- END IF
L610:
  ; [sparrow-postgres.adb:459:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t22 = getelementptr i8, ptr %this_s12479, i64 8  ; field
  %t23 = add i32 0, 2
  %t26 = icmp uge i32 %t23, 0
  %t27 = icmp sge i32 %t23, 0
  %t28 = and i1 %t27, %t26
  %t29 = icmp ule i32 %t23, 4294967295
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L614, label %L613, !prof !1
L613:
  br label %L615
L615:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; bound check
  unreachable
L614:
  %t34 = icmp uge i32 %t23, 0
  %t35 = icmp sge i32 %t23, 0
  %t36 = and i1 %t35, %t34
  %t37 = icmp ule i32 %t23, 4294967295
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L617, label %L616, !prof !1
L616:
  br label %L615  ; bound check
L617:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t22, i32 %t23)
  ; [sparrow-postgres.adb:460:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t40 = getelementptr i8, ptr %this_s12479, i64 8  ; field
  %t42 = load i64, ptr %value_s12481
  %t43 = sext i64 %t42 to i128
  %t44 = and i128 %t43, 65535  ; 'MOD of a power of two
  %t45 = trunc i128 %t44 to i16
  call void @sparrow__buffers__append_big_endian_s4261311799(ptr %t40, i16 %t45)
  br label %L606
  ; -- alternative #2 body (L608)
L608:
  ; [sparrow-postgres.adb:462:13]
  ; IF statement
  ; -- evaluate condition
  %t46 = load i64, ptr %value_s12481
  %t47 = add i64 0, 2147483648
  %t50 = sub nsw i64 0, %t47  ; wrapping here is erroneous or impossible
  %t51 = add i32 0, 2147483647
  %t52 = sext i32 %t51 to i64
  %t53 = icmp sge i64 %t46, %t50
  %t54 = icmp sle i64 %t46, %t52
  %t55 = and i1 %t53, %t54
  %t56 = xor i1 %t55, 1
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L619, label %L620  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L619:
  ; [sparrow-postgres.adb:463:16]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12479)
  br label %L618
L620:
  br label %L618
  ; -- END IF
L618:
  ; [sparrow-postgres.adb:465:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t61 = getelementptr i8, ptr %this_s12479, i64 8  ; field
  %t62 = add i32 0, 4
  %t65 = icmp uge i32 %t62, 0
  %t66 = icmp sge i32 %t62, 0
  %t67 = and i1 %t66, %t65
  %t68 = icmp ule i32 %t62, 4294967295
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L622, label %L621, !prof !1
L621:
  br label %L615  ; bound check
L622:
  %t72 = icmp uge i32 %t62, 0
  %t73 = icmp sge i32 %t62, 0
  %t74 = and i1 %t73, %t72
  %t75 = icmp ule i32 %t62, 4294967295
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L624, label %L623, !prof !1
L623:
  br label %L615  ; bound check
L624:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t61, i32 %t62)
  ; [sparrow-postgres.adb:466:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t78 = getelementptr i8, ptr %this_s12479, i64 8  ; field
  %t80 = load i64, ptr %value_s12481
  %t81 = sext i64 %t80 to i128
  %t82 = and i128 %t81, 4294967295  ; 'MOD of a power of two
  %t83 = trunc i128 %t82 to i32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t78, i32 %t83)
  br label %L606
  ; -- alternative #3 body (L609)
L609:
  ; [sparrow-postgres.adb:468:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t85 = getelementptr i8, ptr %this_s12479, i64 8  ; field
  %t86 = add i32 0, 8
  %t89 = icmp uge i32 %t86, 0
  %t90 = icmp sge i32 %t86, 0
  %t91 = and i1 %t90, %t89
  %t92 = icmp ule i32 %t86, 4294967295
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L626, label %L625, !prof !1
L625:
  br label %L615  ; bound check
L626:
  %t96 = icmp uge i32 %t86, 0
  %t97 = icmp sge i32 %t86, 0
  %t98 = and i1 %t97, %t96
  %t99 = icmp ule i32 %t86, 4294967295
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L628, label %L627, !prof !1
L627:
  br label %L615  ; bound check
L628:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t85, i32 %t86)
  ; [sparrow-postgres.adb:469:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t102 = getelementptr i8, ptr %this_s12479, i64 8  ; field
  %t104 = load i64, ptr %value_s12481
  %t105 = sext i64 %t104 to i128
  %t106 = and i128 %t105, 18446744073709551615  ; 'MOD of a power of two
  %t107 = trunc i128 %t106 to i64
  call void @sparrow__buffers__append_big_endian_s4262150442(ptr %t102, i64 %t107)
  br label %L606
  ; -- END CASE (L606)
L606:
  ret void
}


; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:473:4]
; ============================================================
define void @sparrow__postgres__add_parameter_s2259749591(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %value_s12483 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L630, label %L629, !prof !1  ; stack extent probe
L629:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L630
L630:
  %this_s12482 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %value_s12483
  ; [sparrow-postgres.adb:474:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t6 = getelementptr i8, ptr %this_s12482, i64 8  ; field
  ; apply Unsigned_32 (type conversion)
  %t8 = load {ptr, ptr}, ptr %value_s12483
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
  %t22 = zext i32 0 to i64
  %t23 = zext i32 4294967295 to i64
  %t24 = icmp uge i64 %t19, %t22
  %t25 = icmp sge i64 %t19, 0
  %t26 = and i1 %t25, %t24
  %t27 = icmp ule i64 %t19, %t23
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L632, label %L631, !prof !1
L631:
  br label %L633
L633:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; bound check
  unreachable
L632:
  %t30 = trunc i64 %t19 to i32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t6, i32 %t30)
  ; [sparrow-postgres.adb:475:7]
  ; CALL Append_Text
  ; apply Append_Text (procedure)
  %t32 = getelementptr i8, ptr %this_s12482, i64 8  ; field
  %t33 = load {ptr, ptr}, ptr %value_s12483
  call void @sparrow__buffers__append_text_s3049062459(ptr %t32, {ptr, ptr} %t33)
  ; [sparrow-postgres.adb:476:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12482)
  ret void
}


; ============================================================
; PROCEDURE Add_Bytes
  ; [sparrow-postgres.adb:479:4]
; ============================================================
define void @sparrow__postgres__add_bytes_s2398935535(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %value_s12485 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L635, label %L634, !prof !1  ; stack extent probe
L634:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L635
L635:
  %this_s12484 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %value_s12485
  ; [sparrow-postgres.adb:480:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t6 = getelementptr i8, ptr %this_s12484, i64 8  ; field
  ; apply Unsigned_32 (type conversion)
  %t8 = load {ptr, ptr}, ptr %value_s12485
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
  %t22 = zext i32 0 to i64
  %t23 = zext i32 4294967295 to i64
  %t24 = icmp uge i64 %t19, %t22
  %t25 = icmp sge i64 %t19, 0
  %t26 = and i1 %t25, %t24
  %t27 = icmp ule i64 %t19, %t23
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L637, label %L636, !prof !1
L636:
  br label %L638
L638:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; bound check
  unreachable
L637:
  %t30 = trunc i64 %t19 to i32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t6, i32 %t30)
  ; [sparrow-postgres.adb:481:7]
  ; CALL Append
  ; apply Append (procedure)
  %t32 = getelementptr i8, ptr %this_s12484, i64 8  ; field
  %t33 = load {ptr, ptr}, ptr %value_s12485
  call void @sparrow__buffers__append_s3228682939(ptr %t32, {ptr, ptr} %t33)
  ; [sparrow-postgres.adb:482:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12484)
  ret void
}


; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:485:4]
; ============================================================
define void @sparrow__postgres__add_parameter_s2155834782(ptr nonnull noalias dereferenceable(643) %p0, i64 %p1) {
entry:
  %value_s12487 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L640, label %L639, !prof !1  ; stack extent probe
L639:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L640
L640:
  %this_s12486 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %value_s12487
  ; [sparrow-postgres.adb:486:7]
  ; CALL Append_Integer_Value
  ; apply Append_Integer_Value (procedure)
  ; apply Next_Type (function)
  %t7 = call i32 @sparrow__postgres__next_type_s3867699958(ptr %this_s12486)
  %t8 = load i64, ptr %value_s12487
  call void @sparrow__postgres__append_integer_value_s3163452271(ptr %this_s12486, i32 %t7, i64 %t8)
  ; [sparrow-postgres.adb:487:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12486)
  ret void
}


; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:490:4]
; ============================================================
define void @sparrow__postgres__add_parameter_s2420718606(ptr nonnull noalias dereferenceable(643) %p0, i8 %p1) {
entry:
  %value_s12489 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L642, label %L641, !prof !1  ; stack extent probe
L641:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L642
L642:
  %this_s12488 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %value_s12489
  ; [sparrow-postgres.adb:491:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t6 = getelementptr i8, ptr %this_s12488, i64 8  ; field
  %t7 = add i32 0, 1
  %t10 = icmp uge i32 %t7, 0
  %t11 = icmp sge i32 %t7, 0
  %t12 = and i1 %t11, %t10
  %t13 = icmp ule i32 %t7, 4294967295
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L644, label %L643, !prof !1
L643:
  br label %L645
L645:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L644:
  %t18 = icmp uge i32 %t7, 0
  %t19 = icmp sge i32 %t7, 0
  %t20 = and i1 %t19, %t18
  %t21 = icmp ule i32 %t7, 4294967295
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L647, label %L646, !prof !1
L646:
  br label %L645  ; bound check
L647:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t6, i32 %t7)
  ; [sparrow-postgres.adb:492:7]
  ; CALL Append
  ; apply Append (procedure)
  %t24 = getelementptr i8, ptr %this_s12488, i64 8  ; field
  ; [sparrow-postgres.adb:492:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t25 = load i8, ptr %value_s12489, !range !8
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L649, label %L650  ; IF expression condition
L649:
  br label %L651
L651:
  br label %L648
L650:
  br label %L652
L652:
  br label %L648
L648:
  %t29 = phi i8 [ 1, %L651 ], [ 0, %L652 ]
  %t32 = zext i8 %t29 to i32
  %t33 = icmp sge i32 %t32, 0
  %t34 = icmp sle i32 %t32, 255
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L654, label %L653, !prof !1
L653:
  br label %L645  ; bound check
L654:
  call void @sparrow__buffers__append_s2228589080(ptr %t24, i8 %t29)
  ; [sparrow-postgres.adb:493:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12488)
  ret void
}


; ============================================================
; PROCEDURE Add_Parameter
  ; [sparrow-postgres.adb:496:4]
; ============================================================
define void @sparrow__postgres__add_parameter_s4004566477(ptr nonnull noalias dereferenceable(643) %p0, double %p1) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %value_s12491 = alloca double
  %t64 = alloca [4 x i8]  ; UNCHECKED_CONVERSION buffer
  %t86 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L656, label %L655, !prof !1  ; stack extent probe
L655:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L656
L656:
  ; Frame for nested function access
  %this_s12490 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %value_s12491
  ; [sparrow-postgres.adb:500:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load double, ptr %value_s12491
  %t7 = call double @llvm.fabs.f64(double %t6)
  %t8 = fcmp olt double %t7, 0x7FF0000000000000  ; 'VALID: finite
  %t9 = zext i1 %t8 to i8
  %t11 = icmp ne i8 %t9, 0
  %t12 = xor i1 %t11, 1
  %t10 = zext i1 %t12 to i8
  %t13 = icmp ne i8 %t10, 0
  br i1 %t13, label %L658, label %L659  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L658:
  ; [sparrow-postgres.adb:501:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12490)
  br label %L657

  ; -- ELSIF #1
  ; [sparrow-postgres.adb:502:7]
L659:
  ; apply Next_Type (function)
  %t16 = call i32 @sparrow__postgres__next_type_s3867699958(ptr %this_s12490)
  %t18 = icmp eq i32 %t16, 700
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L660, label %L661  ; ELSIF cond
L660:
  ; [sparrow-postgres.adb:503:10]
  ; IF statement
  ; -- evaluate condition
  %t21 = load double, ptr %value_s12491
  %t23 = fsub double 0.0, %t21
  %t24 = fcmp olt double %t21, 0.0
  %t22 = select i1 %t24, double %t23, double %t21
  ; apply LONG_FLOAT (type conversion)
  %t25 = bitcast i32 2139095039 to float  ; Last'LAST (unconstrained)
  %t26 = fpext float %t25 to double
  %t27 = fcmp ogt double %t22, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L663, label %L664  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L663:
  ; [sparrow-postgres.adb:504:13]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12490)
  br label %L662
L664:
  br label %L662
  ; -- END IF
L662:
  ; [sparrow-postgres.adb:506:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t32 = getelementptr i8, ptr %this_s12490, i64 8  ; field
  %t33 = add i32 0, 4
  %t36 = icmp uge i32 %t33, 0
  %t37 = icmp sge i32 %t33, 0
  %t38 = and i1 %t37, %t36
  %t39 = icmp ule i32 %t33, 4294967295
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L666, label %L665, !prof !1
L665:
  br label %L667
L667:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t41)  ; bound check
  unreachable
L666:
  %t44 = icmp uge i32 %t33, 0
  %t45 = icmp sge i32 %t33, 0
  %t46 = and i1 %t45, %t44
  %t47 = icmp ule i32 %t33, 4294967295
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L669, label %L668, !prof !1
L668:
  br label %L667  ; bound check
L669:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t32, i32 %t33)
  ; [sparrow-postgres.adb:507:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t50 = getelementptr i8, ptr %this_s12490, i64 8  ; field
  ; apply To_Bits (function)
  ; apply FLOAT (type conversion)
  ; apply LONG_FLOAT (type conversion)
  %t52 = bitcast i32 2139095039 to float  ; Last'LAST (unconstrained)
  %t53 = fpext float %t52 to double
  %t54 = fsub double 0.0, %t53
  ; apply LONG_FLOAT (type conversion)
  %t56 = bitcast i32 2139095039 to float  ; Last'LAST (unconstrained)
  %t57 = fpext float %t56 to double
  %t58 = load double, ptr %value_s12491
  %t59 = fcmp olt double %t57, %t58
  %t55 = select i1 %t59, double %t57, double %t58  ; 'MIN
  %t60 = fcmp ogt double %t54, %t55
  %t51 = select i1 %t60, double %t54, double %t55  ; 'MAX
  %t61 = fptrunc double %t51 to float
  %t62 = call float @llvm.fabs.f32(float %t61)
  %t63 = fcmp oeq float %t62, 0x7FF0000000000000
  br i1 %t63, label %L671, label %L670, !prof !0
L671:
  br label %L667  ; value outside the target float type
L670:
  store float %t61, ptr %t64  ; UC src
  %t65 = load i32, ptr %t64  ; UC dst
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t50, i32 %t65)
  br label %L657
L661:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:510:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t67 = getelementptr i8, ptr %this_s12490, i64 8  ; field
  %t68 = add i32 0, 8
  %t71 = icmp uge i32 %t68, 0
  %t72 = icmp sge i32 %t68, 0
  %t73 = and i1 %t72, %t71
  %t74 = icmp ule i32 %t68, 4294967295
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L673, label %L672, !prof !1
L672:
  br label %L667  ; bound check
L673:
  %t78 = icmp uge i32 %t68, 0
  %t79 = icmp sge i32 %t68, 0
  %t80 = and i1 %t79, %t78
  %t81 = icmp ule i32 %t68, 4294967295
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L675, label %L674, !prof !1
L674:
  br label %L667  ; bound check
L675:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t67, i32 %t68)
  ; [sparrow-postgres.adb:511:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t84 = getelementptr i8, ptr %this_s12490, i64 8  ; field
  ; apply To_Bits (function)
  %t85 = load double, ptr %value_s12491
  store double %t85, ptr %t86  ; UC src
  %t87 = load i64, ptr %t86  ; UC dst
  call void @sparrow__buffers__append_big_endian_s4262150442(ptr %t84, i64 %t87)
  br label %L657
  ; -- END IF
L657:
  ; [sparrow-postgres.adb:513:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12490)
  ret void
}


; ============================================================
; PROCEDURE Add_Timestamp
  ; [sparrow-postgres.adb:516:4]
; ============================================================
define void @sparrow__postgres__add_timestamp_s3285856434(ptr nonnull noalias dereferenceable(643) %p0, i64 %p1) {
entry:
  %value_s12501 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L677, label %L676, !prof !1  ; stack extent probe
L676:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L677
L677:
  %this_s12500 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %value_s12501
  ; [sparrow-postgres.adb:517:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t6 = getelementptr i8, ptr %this_s12500, i64 8  ; field
  %t7 = add i32 0, 8
  %t10 = icmp uge i32 %t7, 0
  %t11 = icmp sge i32 %t7, 0
  %t12 = and i1 %t11, %t10
  %t13 = icmp ule i32 %t7, 4294967295
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L679, label %L678, !prof !1
L678:
  br label %L680
L680:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L679:
  %t18 = icmp uge i32 %t7, 0
  %t19 = icmp sge i32 %t7, 0
  %t20 = and i1 %t19, %t18
  %t21 = icmp ule i32 %t7, 4294967295
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L682, label %L681, !prof !1
L681:
  br label %L680  ; bound check
L682:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t6, i32 %t7)
  ; [sparrow-postgres.adb:518:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Long (type conversion)
  %t23 = load i64, ptr %value_s12501
  ; bound check omitted: the operands confine the value to Long
  %t24 = add i64 0, -9223372036854775808  ; First'FIRST
  %t27 = add nsw i64 %t24, 946684800000000  ; wrapping here is erroneous or impossible
  %t28 = icmp slt i64 %t23, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L684, label %L685  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L684:
  ; [sparrow-postgres.adb:519:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12500)
  ; [sparrow-postgres.adb:520:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t33 = getelementptr i8, ptr %this_s12500, i64 8  ; field
  %t34 = add i32 0, 0
  %t37 = zext i32 %t34 to i64
  %t38 = icmp uge i64 %t37, 0
  %t39 = icmp sge i32 %t34, 0
  %t40 = and i1 %t39, %t38
  %t41 = icmp ule i64 %t37, 18446744073709551615
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L687, label %L686, !prof !1
L686:
  br label %L680  ; bound check
L687:
  %t43 = sext i32 %t34 to i64
  call void @sparrow__buffers__append_big_endian_s4262150442(ptr %t33, i64 %t43)
  br label %L683
L685:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:522:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t45 = getelementptr i8, ptr %this_s12500, i64 8  ; field
  ; apply Long (type conversion)
  %t47 = load i64, ptr %value_s12501
  ; bound check omitted: the operands confine the value to Long
  %t50 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t47, i64 946684800000000)
  %t51 = extractvalue {i64, i1} %t50, 0
  %t52 = extractvalue {i64, i1} %t50, 1
  br i1 %t52, label %L688, label %L689, !prof !0
L688:
  br label %L680  ; arithmetic overflow
L689:
  %t53 = sext i64 %t51 to i128
  %t54 = and i128 %t53, 18446744073709551615  ; 'MOD of a power of two
  %t55 = trunc i128 %t54 to i64
  call void @sparrow__buffers__append_big_endian_s4262150442(ptr %t45, i64 %t55)
  br label %L683
  ; -- END IF
L683:
  ; [sparrow-postgres.adb:524:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12500)
  ret void
}


; ============================================================
; PROCEDURE Add_Null
  ; [sparrow-postgres.adb:527:4]
; ============================================================
define void @sparrow__postgres__add_null_s2757904373(ptr nonnull noalias dereferenceable(643) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L691, label %L690, !prof !1  ; stack extent probe
L690:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L691
L691:
  %this_s12502 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:528:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t6 = getelementptr i8, ptr %this_s12502, i64 8  ; field
  %t7 = add i64 0, 4294967295
  %t10 = zext i32 0 to i64
  %t11 = zext i32 4294967295 to i64
  %t12 = icmp uge i64 %t7, %t10
  %t13 = icmp sge i64 %t7, 0
  %t14 = and i1 %t13, %t12
  %t15 = icmp ule i64 %t7, %t11
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L693, label %L692, !prof !1
L692:
  br label %L694
L694:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L693:
  %t18 = trunc i64 %t7 to i32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t6, i32 %t18)
  ; [sparrow-postgres.adb:529:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12502)
  ret void
}


; ============================================================
; PROCEDURE Begin_Array
  ; [sparrow-postgres.adb:532:4]
; ============================================================
define void @sparrow__postgres__begin_array_s2430196439(ptr nonnull noalias dereferenceable(643) %p0, i32 %p1, i32 %p2) {
entry:
  %element_type_s12504 = alloca i32
  %count_s12505 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L696, label %L695, !prof !1  ; stack extent probe
L695:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L696
L696:
  %this_s12503 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %element_type_s12504
  store i32 %p2, ptr %count_s12505
  ; [sparrow-postgres.adb:533:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12503, i64 102  ; field
  %t7 = load i32, ptr %t6  ; .Elements_Missing
  %t8 = add i32 0, 0
  %t9 = icmp ne i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L698, label %L699  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L698:
  ; [sparrow-postgres.adb:534:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12503)
  br label %L697
L699:
  br label %L697
  ; -- END IF
L697:
  ; [sparrow-postgres.adb:536:7]
  ; ASSIGN .Array_Start :=
  %t14 = getelementptr i8, ptr %this_s12503, i64 70  ; field
  %t16 = getelementptr i8, ptr %this_s12503, i64 8  ; field
  %t17 = getelementptr i8, ptr %t16, i64 16  ; field
  %t18 = load i32, ptr %t17  ; .Length
  %t19 = add i32 0, 1
  %t21 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t18, i32 %t19)
  %t22 = extractvalue {i32, i1} %t21, 0
  %t23 = extractvalue {i32, i1} %t21, 1
  br i1 %t23, label %L700, label %L701, !prof !0
L700:
  br label %L702
L702:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; arithmetic overflow
  unreachable
L701:
  %t27 = icmp sge i32 %t22, 1
  %t28 = icmp sle i32 %t22, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L704, label %L703, !prof !1
L703:
  br label %L702  ; bound check
L704:
  store i32 %t22, ptr %t14  ; assignment
  ; [sparrow-postgres.adb:537:7]
  ; ASSIGN .Element_Type :=
  %t31 = getelementptr i8, ptr %this_s12503, i64 98  ; field
  %t32 = load i32, ptr %element_type_s12504
  ; bound check omitted: the operands confine the value to Type_Oid
  store i32 %t32, ptr %t31  ; assignment
  ; [sparrow-postgres.adb:538:7]
  ; ASSIGN .Elements_Missing :=
  %t34 = getelementptr i8, ptr %this_s12503, i64 102  ; field
  %t35 = load i32, ptr %count_s12505, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t35, ptr %t34  ; assignment
  ; [sparrow-postgres.adb:539:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t37 = getelementptr i8, ptr %this_s12503, i64 8  ; field
  %t38 = add i32 0, 0
  %t41 = icmp uge i32 %t38, 0
  %t42 = icmp sge i32 %t38, 0
  %t43 = and i1 %t42, %t41
  %t44 = icmp ule i32 %t38, 4294967295
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L706, label %L705, !prof !1
L705:
  br label %L702  ; bound check
L706:
  %t48 = icmp uge i32 %t38, 0
  %t49 = icmp sge i32 %t38, 0
  %t50 = and i1 %t49, %t48
  %t51 = icmp ule i32 %t38, 4294967295
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L708, label %L707, !prof !1
L707:
  br label %L702  ; bound check
L708:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t37, i32 %t38)
  ; [sparrow-postgres.adb:540:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t54 = getelementptr i8, ptr %this_s12503, i64 8  ; field
  ; [sparrow-postgres.adb:540:54]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t55 = load i32, ptr %count_s12505, !range !7
  %t56 = add i32 0, 0
  %t57 = icmp eq i32 %t55, %t56
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L710, label %L711  ; IF expression condition
L710:
  %t60 = add i32 0, 0
  br label %L712
L712:
  br label %L709
L711:
  %t61 = add i32 0, 1
  br label %L713
L713:
  br label %L709
L709:
  %t62 = phi i32 [ %t60, %L712 ], [ %t61, %L713 ]
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t54, i32 %t62)
  ; [sparrow-postgres.adb:541:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t64 = getelementptr i8, ptr %this_s12503, i64 8  ; field
  %t65 = add i32 0, 0
  %t68 = icmp uge i32 %t65, 0
  %t69 = icmp sge i32 %t65, 0
  %t70 = and i1 %t69, %t68
  %t71 = icmp ule i32 %t65, 4294967295
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L715, label %L714, !prof !1
L714:
  br label %L702  ; bound check
L715:
  %t75 = icmp uge i32 %t65, 0
  %t76 = icmp sge i32 %t65, 0
  %t77 = and i1 %t76, %t75
  %t78 = icmp ule i32 %t65, 4294967295
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L717, label %L716, !prof !1
L716:
  br label %L702  ; bound check
L717:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t64, i32 %t65)
  ; [sparrow-postgres.adb:542:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t81 = getelementptr i8, ptr %this_s12503, i64 8  ; field
  ; apply Unsigned_32 (type conversion)
  %t82 = load i32, ptr %element_type_s12504
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t81, i32 %t82)
  ; [sparrow-postgres.adb:543:7]
  ; IF statement
  ; -- evaluate condition
  %t83 = load i32, ptr %count_s12505, !range !7
  %t84 = add i32 0, 0
  %t85 = icmp sgt i32 %t83, %t84
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br i1 %t87, label %L719, label %L720  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L719:
  ; [sparrow-postgres.adb:544:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t89 = getelementptr i8, ptr %this_s12503, i64 8  ; field
  ; apply Unsigned_32 (type conversion)
  %t90 = load i32, ptr %count_s12505, !range !7
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t89, i32 %t90)
  ; [sparrow-postgres.adb:545:10]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t92 = getelementptr i8, ptr %this_s12503, i64 8  ; field
  %t93 = add i32 0, 1
  %t96 = icmp uge i32 %t93, 0
  %t97 = icmp sge i32 %t93, 0
  %t98 = and i1 %t97, %t96
  %t99 = icmp ule i32 %t93, 4294967295
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L722, label %L721, !prof !1
L721:
  br label %L702  ; bound check
L722:
  %t103 = icmp uge i32 %t93, 0
  %t104 = icmp sge i32 %t93, 0
  %t105 = and i1 %t104, %t103
  %t106 = icmp ule i32 %t93, 4294967295
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L724, label %L723, !prof !1
L723:
  br label %L702  ; bound check
L724:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t92, i32 %t93)
  br label %L718
L720:
  br label %L718
  ; -- END IF
L718:
  ret void
}


; ============================================================
; PROCEDURE Element_Added
  ; [sparrow-postgres.adb:549:4]
; ============================================================
define void @sparrow__postgres__element_added_s2757904373(ptr nonnull noalias nocapture dereferenceable(643) %p0) {
entry:
  %this_s12507 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:550:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12507, i64 102  ; field
  %t7 = load i32, ptr %t6  ; .Elements_Missing
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L728, label %L729  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L728:
  ; [sparrow-postgres.adb:551:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12507)
  br label %L727
L729:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:553:10]
  ; ASSIGN .Elements_Missing :=
  %t14 = getelementptr i8, ptr %this_s12507, i64 102  ; field
  %t16 = getelementptr i8, ptr %this_s12507, i64 102  ; field
  %t17 = load i32, ptr %t16  ; .Elements_Missing
  %t18 = add i32 0, 1
  %t20 = sub nsw i32 %t17, %t18  ; wrapping here is erroneous or impossible
  %t23 = icmp sge i32 %t20, 0
  %t24 = icmp sle i32 %t20, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L731, label %L730, !prof !1
L730:
  br label %L732
L732:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L731:
  store i32 %t20, ptr %t14  ; assignment
  br label %L727
  ; -- END IF
L727:
  ret void
}


; ============================================================
; PROCEDURE Add_Element
  ; [sparrow-postgres.adb:557:4]
; ============================================================
define void @sparrow__postgres__add_element_s2259749591(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1) {
entry:
  %value_s12509 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L734, label %L733, !prof !1  ; stack extent probe
L733:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L734
L734:
  %this_s12508 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %value_s12509
  ; [sparrow-postgres.adb:558:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t6 = getelementptr i8, ptr %this_s12508, i64 8  ; field
  ; apply Unsigned_32 (type conversion)
  %t8 = load {ptr, ptr}, ptr %value_s12509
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
  %t22 = zext i32 0 to i64
  %t23 = zext i32 4294967295 to i64
  %t24 = icmp uge i64 %t19, %t22
  %t25 = icmp sge i64 %t19, 0
  %t26 = and i1 %t25, %t24
  %t27 = icmp ule i64 %t19, %t23
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L736, label %L735, !prof !1
L735:
  br label %L737
L737:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; bound check
  unreachable
L736:
  %t30 = trunc i64 %t19 to i32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t6, i32 %t30)
  ; [sparrow-postgres.adb:559:7]
  ; CALL Append_Text
  ; apply Append_Text (procedure)
  %t32 = getelementptr i8, ptr %this_s12508, i64 8  ; field
  %t33 = load {ptr, ptr}, ptr %value_s12509
  call void @sparrow__buffers__append_text_s3049062459(ptr %t32, {ptr, ptr} %t33)
  ; [sparrow-postgres.adb:560:7]
  ; CALL Element_Added
  ; apply Element_Added (procedure)
  call void @sparrow__postgres__element_added_s2757904373(ptr %this_s12508)
  ret void
}


; ============================================================
; PROCEDURE Add_Element
  ; [sparrow-postgres.adb:563:4]
; ============================================================
define void @sparrow__postgres__add_element_s2155834782(ptr nonnull noalias dereferenceable(643) %p0, i64 %p1) {
entry:
  %value_s12511 = alloca i64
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
  %this_s12510 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %value_s12511
  ; [sparrow-postgres.adb:564:7]
  ; CALL Append_Integer_Value
  ; apply Append_Integer_Value (procedure)
  %t7 = getelementptr i8, ptr %this_s12510, i64 98  ; field
  %t8 = load i32, ptr %t7  ; .Element_Type
  %t9 = load i64, ptr %value_s12511
  call void @sparrow__postgres__append_integer_value_s3163452271(ptr %this_s12510, i32 %t8, i64 %t9)
  ; [sparrow-postgres.adb:565:7]
  ; CALL Element_Added
  ; apply Element_Added (procedure)
  call void @sparrow__postgres__element_added_s2757904373(ptr %this_s12510)
  ret void
}


; ============================================================
; PROCEDURE End_Array
  ; [sparrow-postgres.adb:568:4]
; ============================================================
define void @sparrow__postgres__end_array_s2757904373(ptr nonnull noalias dereferenceable(643) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L741, label %L740, !prof !1  ; stack extent probe
L740:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L741
L741:
  %this_s12512 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:569:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12512, i64 102  ; field
  %t7 = load i32, ptr %t6  ; .Elements_Missing
  %t8 = add i32 0, 0
  %t9 = icmp ne i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L743, label %L744  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L743:
  ; [sparrow-postgres.adb:570:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12512)
  ; [sparrow-postgres.adb:571:10]
  ; ASSIGN .Elements_Missing :=
  %t14 = getelementptr i8, ptr %this_s12512, i64 102  ; field
  %t15 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t15, ptr %t14  ; assignment
  br label %L742
L744:
  br label %L742
  ; -- END IF
L742:
  ; [sparrow-postgres.adb:573:7]
  ; IF statement
  ; -- evaluate condition
  %t17 = getelementptr i8, ptr %this_s12512, i64 8  ; field
  %t18 = getelementptr i8, ptr %t17, i64 16  ; field
  %t19 = load i32, ptr %t18  ; .Length
  %t20 = add i32 0, 3
  %t21 = icmp sge i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_check748
Landthen_check748:
  br i1 %t23, label %Landthen_right746, label %Landthen_done747
Landthen_right746:
  %t25 = getelementptr i8, ptr %this_s12512, i64 70  ; field
  %t26 = load i32, ptr %t25  ; .Array_Start
  %t28 = getelementptr i8, ptr %this_s12512, i64 8  ; field
  %t29 = getelementptr i8, ptr %t28, i64 16  ; field
  %t30 = load i32, ptr %t29  ; .Length
  %t31 = add i32 0, 3
  %t33 = sub nsw i32 %t30, %t31  ; wrapping here is erroneous or impossible
  %t34 = icmp sle i32 %t26, %t33
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Landthen_merge749
Landthen_merge749:
  br label %Landthen_done747
Landthen_done747:
  %t37 = phi i1 [ false, %Landthen_check748 ], [ %t36, %Landthen_merge749 ]
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L750, label %L751  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L750:
  ; [sparrow-postgres.adb:574:10]
  ; CALL Overwrite_Big_Endian
  ; apply Overwrite_Big_Endian (procedure)
  %t41 = getelementptr i8, ptr %this_s12512, i64 8  ; field
  %t43 = getelementptr i8, ptr %this_s12512, i64 70  ; field
  %t44 = load i32, ptr %t43  ; .Array_Start
  ; apply Unsigned_32 (type conversion)
  %t46 = getelementptr i8, ptr %this_s12512, i64 8  ; field
  %t47 = getelementptr i8, ptr %t46, i64 16  ; field
  %t48 = load i32, ptr %t47  ; .Length
  %t50 = getelementptr i8, ptr %this_s12512, i64 70  ; field
  %t51 = load i32, ptr %t50  ; .Array_Start
  %t53 = sub nsw i32 %t48, %t51  ; wrapping here is erroneous or impossible
  %t54 = add i32 0, 3
  %t56 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t53, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L752, label %L753, !prof !0
L752:
  br label %L754
L754:
  %t59 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t59)  ; arithmetic overflow
  unreachable
L753:
  %t62 = icmp uge i32 %t57, 0
  %t63 = icmp sge i32 %t57, 0
  %t64 = and i1 %t63, %t62
  %t65 = icmp ule i32 %t57, 4294967295
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L756, label %L755, !prof !1
L755:
  br label %L754  ; bound check
L756:
  call void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr %t41, i32 %t44, i32 %t57)
  br label %L745
L751:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:577:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12512)
  br label %L745
  ; -- END IF
L745:
  ; [sparrow-postgres.adb:579:7]
  ; CALL Added
  ; apply Added (procedure)
  call void @sparrow__postgres__added_s2757904373(ptr %this_s12512)
  ret void
}


; ============================================================
; PROCEDURE Execute
  ; [sparrow-postgres.adb:582:4]
; ============================================================
define void @sparrow__postgres__execute_s2757904373(ptr nonnull noalias nocapture dereferenceable(643) %p0) {
entry:
  %this_s12513 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:583:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12513, i64 74  ; field
  %t7 = load i32, ptr %t6  ; .Parameters_Missing
  %t8 = add i32 0, 0
  %t9 = icmp ne i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check762
Lorelse_check762:
  br i1 %t11, label %Lorelse_done761, label %Lorelse_right760
Lorelse_right760:
  %t13 = getelementptr i8, ptr %this_s12513, i64 102  ; field
  %t14 = load i32, ptr %t13  ; .Elements_Missing
  %t15 = add i32 0, 0
  %t16 = icmp ne i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_merge763
Lorelse_merge763:
  br label %Lorelse_done761
Lorelse_done761:
  %t19 = phi i1 [ true, %Lorelse_check762 ], [ %t18, %Lorelse_merge763 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L764, label %L765  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L764:
  ; [sparrow-postgres.adb:584:10]
  ; CALL Unsendable
  ; apply Unsendable (procedure)
  call void @sparrow__postgres__unsendable_s2757904373(ptr %this_s12513)
  br label %L759
L765:
  br label %L759
  ; -- END IF
L759:
  ret void
}


; ============================================================
; PROCEDURE Sync
  ; [sparrow-postgres.adb:588:4]
; ============================================================
define void @sparrow__postgres__sync_s2757904373(ptr nonnull noalias dereferenceable(643) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L767, label %L766, !prof !1  ; stack extent probe
L766:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L767
L767:
  %this_s12514 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:589:7]
  ; CALL Append
  ; apply Append (procedure)
  %t6 = getelementptr i8, ptr %this_s12514, i64 8  ; field
  %t10 = zext i8 83 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L769, label %L768, !prof !1
L768:
  br label %L770
L770:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L769:
  call void @sparrow__buffers__append_s2228589080(ptr %t6, i8 83)
  ret void
}


; ============================================================
; PROCEDURE Discard_Unsent
  ; [sparrow-postgres.adb:592:4]
; ============================================================
define void @sparrow__postgres__discard_unsent_s2757904373(ptr nonnull noalias dereferenceable(643) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L772, label %L771, !prof !1  ; stack extent probe
L771:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L772
L772:
  %this_s12515 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:593:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t6 = getelementptr i8, ptr %this_s12515, i64 8  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t6)
  ; [sparrow-postgres.adb:594:7]
  ; ASSIGN .Overflowed :=
  %t8 = getelementptr i8, ptr %this_s12515, i64 8  ; field
  %t9 = getelementptr i8, ptr %t8, i64 20  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t9  ; assignment
  ; [sparrow-postgres.adb:595:7]
  ; ASSIGN .Parameters_Missing :=
  %t12 = getelementptr i8, ptr %this_s12515, i64 74  ; field
  %t13 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t13, ptr %t12  ; assignment
  ; [sparrow-postgres.adb:596:7]
  ; ASSIGN .Elements_Missing :=
  %t15 = getelementptr i8, ptr %this_s12515, i64 102  ; field
  %t16 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t16, ptr %t15  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Send_Execute
  ; [sparrow-postgres.adb:603:4]
; ============================================================
define void @sparrow__postgres__send_execute_s3927641191(ptr nonnull noalias dereferenceable(643) %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %stream_s12518 = alloca {ptr, ptr}
  %name_first_s12521 = alloca i32
  %count_s12522 = alloca i32
  %values_s12523 = alloca {ptr, ptr}
  %t125 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.141 = alloca [2 x i32]  ; bounds for 1 dims
  %lengths_s12524 = alloca {ptr, ptr}
  %t175 = alloca i32
  %a.bounds.slot.184 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.191 = alloca [2 x i32]  ; bounds for 1 dims
  %formats_s12525 = alloca {ptr, ptr}
  %t225 = alloca i32
  %a.bounds.slot.234 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.241 = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12526 = alloca i32  ; loop parameter
  %length_s12527 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L774, label %L773, !prof !1  ; stack extent probe
L773:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L774
L774:
  %this_s12517 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %stream_s12518
  %next_s12519 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %sent_s12520 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:604:7]
  ; CONST Name_First : i32
  %t5 = load i32, ptr %next_s12519, !range !10
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t5, ptr %name_first_s12521
  ; [sparrow-postgres.adb:605:7]
  ; VAR Count : i32
  ; [sparrow-postgres.adb:607:7]
  ; ASSIGN Sent :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sent_s12520  ; assignment
  ; [sparrow-postgres.adb:608:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L775
  ; -- loop header (L775)
L775:
  ; -- WHILE condition
  %t9 = load i32, ptr %next_s12519, !range !10
  %t11 = load {ptr, ptr}, ptr %stream_s12518
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = icmp sle i32 %t9, %a1.last
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Landthen_check780
Landthen_check780:
  br i1 %t17, label %Landthen_right778, label %Landthen_done779
Landthen_right778:
  ; apply Stream (symbol)
  %t18 = load {ptr, ptr}, ptr %stream_s12518
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds.20 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %t25 = load i32, ptr %next_s12519, !range !10
  %a.last = sext i32 %t25 to i64
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last.24 to i64
  %index.offset = sub i64 %a.last, %t27  ; index - first
  %t30 = sub i64 %t28, %t27
  %t31 = add i64 %t30, 1
  %t32 = icmp slt i64 %t31, 1
  %index.room = select i1 %t32, i64 0, i64 %t31  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L781, label %L782, !prof !0
L781:
  br label %L783
L783:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t35)  ; index check failed
  unreachable
L782:
  %t36 = sext i32 %t25 to i64
  %t37 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t36, %t37  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t42 = icmp ne i8 %a.elt, 0
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Landthen_merge784
Landthen_merge784:
  br label %Landthen_done779
Landthen_done779:
  %t45 = phi i1 [ false, %Landthen_check780 ], [ %t44, %Landthen_merge784 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L776, label %L777  ; WHILE cond -> body/exit
  ; -- loop body (L776)
L776:
  ; [sparrow-postgres.adb:609:10]
  ; ASSIGN Next :=
  %t48 = load i32, ptr %next_s12519, !range !10
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L785, label %L786, !prof !0
L785:
  br label %L783  ; arithmetic overflow
L786:
  %t57 = icmp sge i32 %t52, 1
  %t58 = icmp sle i32 %t52, 2147483647
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L788, label %L787, !prof !1
L787:
  br label %L783  ; bound check
L788:
  store i32 %t52, ptr %next_s12519  ; assignment
  ; -- back to loop header
  br label %L775
  ; -- END LOOP (L777)
L777:
  ; [sparrow-postgres.adb:611:7]
  ; IF statement
  ; -- evaluate condition
  %t60 = load i32, ptr %next_s12519, !range !10
  %t62 = load {ptr, ptr}, ptr %stream_s12518
  %a.bounds.63 = extractvalue {ptr, ptr} %t62, 1
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = add i32 0, 2
  %t68 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.65, i32 %t66)
  %t69 = extractvalue {i32, i1} %t68, 0
  %t70 = extractvalue {i32, i1} %t68, 1
  br i1 %t70, label %L790, label %L791, !prof !0
L790:
  br label %L783  ; arithmetic overflow
L791:
  %t71 = icmp sgt i32 %t60, %t69
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L792, label %L793  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L792:
  ; [sparrow-postgres.adb:612:10]
  ; RETURN from Send_Execute
  ret void
L793:
  br label %L789
  ; -- END IF
L789:
  ; [sparrow-postgres.adb:614:7]
  ; ASSIGN Count :=
  ; apply Short (function)
  %t74 = load {ptr, ptr}, ptr %stream_s12518
  %t75 = load i32, ptr %next_s12519, !range !10
  %t76 = add i32 0, 1
  %t78 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t75, i32 %t76)
  %t79 = extractvalue {i32, i1} %t78, 0
  %t80 = extractvalue {i32, i1} %t78, 1
  br i1 %t80, label %L794, label %L795, !prof !0
L794:
  br label %L783  ; arithmetic overflow
L795:
  %t81 = call i32 @sparrow__postgres_wire__short_s2920819091({ptr, ptr} %t74, i32 %t79)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t81, ptr %count_s12522  ; assignment
  ; [sparrow-postgres.adb:615:7]
  ; ASSIGN Next :=
  %t83 = load i32, ptr %next_s12519, !range !10
  %t84 = add i32 0, 3
  %t86 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t83, i32 %t84)
  %t87 = extractvalue {i32, i1} %t86, 0
  %t88 = extractvalue {i32, i1} %t86, 1
  br i1 %t88, label %L796, label %L797, !prof !0
L796:
  br label %L783  ; arithmetic overflow
L797:
  %t92 = icmp sge i32 %t87, 1
  %t93 = icmp sle i32 %t87, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L799, label %L798, !prof !1
L798:
  br label %L783  ; bound check
L799:
  store i32 %t87, ptr %next_s12519  ; assignment
  ; [sparrow-postgres.adb:616:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:617:10]
  ; VAR Values : {ptr, ptr}
  %t96 = add i32 0, 1
  %t97 = load i32, ptr %count_s12522, !range !7
  %t98 = icmp sgt i32 %t96, %t97
  %t95 = select i1 %t98, i32 %t96, i32 %t97  ; 'MAX
  %t102 = icmp slt i32 1, 1
  %t103 = icmp sgt i32 %t95, 2147483647
  %t104 = or i1 %t102, %t103
  %t105 = icmp sle i32 1, %t95
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L800, label %L801, !prof !0
L800:
  br label %L783  ; index range not compatible with index subtype
L801:
  %t108 = sext i32 1 to i64
  %t109 = sext i32 %t95 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %t114 = mul i64 %t113, 8
  %t115 = icmp slt i64 %t114, 0
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = icmp ugt i64 %t116, 2147483647
  br i1 %t117, label %L802, label %L803, !prof !0
L802:
  br label %L804
L804:
  %t118 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t118)  ; aggregate size exceeds INTEGER range
  unreachable
L803:
  %stack.now.119 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.120 = ptrtoint ptr %stack.now.119 to i64
  %frame.reaches = sub i64 %stack.now.addr.120, %t116  ; where this frame reaches
  %stack.floor.122 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.123 = icmp ugt i64 %frame.reaches, %stack.floor.122
  br i1 %stack.fits.123, label %L806, label %L805, !prof !1  ; stack extent probe
L805:
  call void @__ada_stack_check(i64 %t116)  ; storage exhaustion check
  br label %L806
L806:
  %t124 = alloca i8, i64 %t116, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t124)
  %t126 = icmp sgt i32 1, %t95
  br i1 %t126, label %L810, label %L807, !prof !5  ; -> loop.exit / loop.init
L807:
  store i32 1, ptr %t125
  %iteration.mark.127 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L808
L808:
  %t128 = load i32, ptr %t125
  %t129 = sub i32 %t128, 1
  %t131 = getelementptr i64, ptr %t124, i32 %t129
  store i64 0, ptr %t131
  br label %L809
L809:
  %t132 = icmp eq i32 %t128, %t95
  br i1 %t132, label %L810, label %L811  ; -> loop.exit / loop.inc
L811:
  %t133 = add nsw i32 %t128, 1
  store i32 %t133, ptr %t125
  br label %L808
L810:
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.135
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t95, ptr %a1.last.addr.136
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t124, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.139 = extractvalue {ptr, ptr} %fat, 0
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.slot.141, i32 0
  store i32 1, ptr %a1.first.addr.142
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.slot.141, i32 1
  store i32 %t95, ptr %a1.last.addr.143
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %a.data.139, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr %a.bounds.slot.141, 1
  store {ptr, ptr} %fat.145, ptr %values_s12523
  ; [sparrow-postgres.adb:618:10]
  ; VAR Lengths : {ptr, ptr}
  %t147 = add i32 0, 1
  %t148 = load i32, ptr %count_s12522, !range !7
  %t149 = icmp sgt i32 %t147, %t148
  %t146 = select i1 %t149, i32 %t147, i32 %t148  ; 'MAX
  %t153 = icmp slt i32 1, 1
  %t154 = icmp sgt i32 %t146, 2147483647
  %t155 = or i1 %t153, %t154
  %t156 = icmp sle i32 1, %t146
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L812, label %L813, !prof !0
L812:
  br label %L783  ; index range not compatible with index subtype
L813:
  %t159 = sext i32 1 to i64
  %t160 = sext i32 %t146 to i64
  %t161 = sub i64 %t160, %t159
  %t162 = add i64 %t161, 1
  %t163 = icmp sgt i64 %t159, %t160
  %t164 = select i1 %t163, i64 0, i64 %t162
  %t165 = mul i64 %t164, 4
  %t166 = icmp slt i64 %t165, 0
  %t167 = select i1 %t166, i64 0, i64 %t165
  %t168 = icmp ugt i64 %t167, 2147483647
  br i1 %t168, label %L814, label %L815, !prof !0
L814:
  br label %L804  ; aggregate size exceeds INTEGER range
L815:
  %stack.now.169 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.170 = ptrtoint ptr %stack.now.169 to i64
  %frame.reaches.171 = sub i64 %stack.now.addr.170, %t167  ; where this frame reaches
  %stack.floor.172 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.173 = icmp ugt i64 %frame.reaches.171, %stack.floor.172
  br i1 %stack.fits.173, label %L817, label %L816, !prof !1  ; stack extent probe
L816:
  call void @__ada_stack_check(i64 %t167)  ; storage exhaustion check
  br label %L817
L817:
  %t174 = alloca i8, i64 %t167, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t174)
  %t176 = icmp sgt i32 1, %t146
  br i1 %t176, label %L821, label %L818, !prof !5  ; -> loop.exit / loop.init
L818:
  store i32 1, ptr %t175
  %iteration.mark.177 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L819
L819:
  %t178 = load i32, ptr %t175
  %t179 = sub i32 %t178, 1
  %t180 = add i32 0, 0
  %t181 = getelementptr i32, ptr %t174, i32 %t179
  store i32 %t180, ptr %t181
  br label %L820
L820:
  %t182 = icmp eq i32 %t178, %t146
  br i1 %t182, label %L821, label %L822  ; -> loop.exit / loop.inc
L822:
  %t183 = add nsw i32 %t178, 1
  store i32 %t183, ptr %t175
  br label %L819
L821:
  %a1.first.addr.185 = getelementptr inbounds i32, ptr %a.bounds.slot.184, i32 0
  store i32 1, ptr %a1.first.addr.185
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.slot.184, i32 1
  store i32 %t146, ptr %a1.last.addr.186
  %fat.data.187 = insertvalue {ptr, ptr} undef, ptr %t174, 0
  %fat.188 = insertvalue {ptr, ptr} %fat.data.187, ptr %a.bounds.slot.184, 1
  %a.data.189 = extractvalue {ptr, ptr} %fat.188, 0
  %a1.first.addr.192 = getelementptr inbounds i32, ptr %a.bounds.slot.191, i32 0
  store i32 1, ptr %a1.first.addr.192
  %a1.last.addr.193 = getelementptr inbounds i32, ptr %a.bounds.slot.191, i32 1
  store i32 %t146, ptr %a1.last.addr.193
  %fat.data.194 = insertvalue {ptr, ptr} undef, ptr %a.data.189, 0
  %fat.195 = insertvalue {ptr, ptr} %fat.data.194, ptr %a.bounds.slot.191, 1
  store {ptr, ptr} %fat.195, ptr %lengths_s12524
  ; [sparrow-postgres.adb:619:10]
  ; CONST Formats : {ptr, ptr}
  %t197 = add i32 0, 1
  %t198 = load i32, ptr %count_s12522, !range !7
  %t199 = icmp sgt i32 %t197, %t198
  %t196 = select i1 %t199, i32 %t197, i32 %t198  ; 'MAX
  %t203 = icmp slt i32 1, 1
  %t204 = icmp sgt i32 %t196, 2147483647
  %t205 = or i1 %t203, %t204
  %t206 = icmp sle i32 1, %t196
  %t207 = and i1 %t205, %t206
  br i1 %t207, label %L823, label %L824, !prof !0
L823:
  br label %L783  ; index range not compatible with index subtype
L824:
  %t209 = sext i32 1 to i64
  %t210 = sext i32 %t196 to i64
  %t211 = sub i64 %t210, %t209
  %t212 = add i64 %t211, 1
  %t213 = icmp sgt i64 %t209, %t210
  %t214 = select i1 %t213, i64 0, i64 %t212
  %t215 = mul i64 %t214, 4
  %t216 = icmp slt i64 %t215, 0
  %t217 = select i1 %t216, i64 0, i64 %t215
  %t218 = icmp ugt i64 %t217, 2147483647
  br i1 %t218, label %L825, label %L826, !prof !0
L825:
  br label %L804  ; aggregate size exceeds INTEGER range
L826:
  %stack.now.219 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.220 = ptrtoint ptr %stack.now.219 to i64
  %frame.reaches.221 = sub i64 %stack.now.addr.220, %t217  ; where this frame reaches
  %stack.floor.222 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.223 = icmp ugt i64 %frame.reaches.221, %stack.floor.222
  br i1 %stack.fits.223, label %L828, label %L827, !prof !1  ; stack extent probe
L827:
  call void @__ada_stack_check(i64 %t217)  ; storage exhaustion check
  br label %L828
L828:
  %t224 = alloca i8, i64 %t217, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t224)
  %t226 = icmp sgt i32 1, %t196
  br i1 %t226, label %L832, label %L829, !prof !5  ; -> loop.exit / loop.init
L829:
  store i32 1, ptr %t225
  %iteration.mark.227 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L830
L830:
  %t228 = load i32, ptr %t225
  %t229 = sub i32 %t228, 1
  %t231 = getelementptr i32, ptr %t224, i32 %t229
  store i32 1, ptr %t231
  br label %L831
L831:
  %t232 = icmp eq i32 %t228, %t196
  br i1 %t232, label %L832, label %L833  ; -> loop.exit / loop.inc
L833:
  %t233 = add nsw i32 %t228, 1
  store i32 %t233, ptr %t225
  br label %L830
L832:
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.slot.234, i32 0
  store i32 1, ptr %a1.first.addr.235
  %a1.last.addr.236 = getelementptr inbounds i32, ptr %a.bounds.slot.234, i32 1
  store i32 %t196, ptr %a1.last.addr.236
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %t224, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr %a.bounds.slot.234, 1
  %a.data.239 = extractvalue {ptr, ptr} %fat.238, 0
  %a1.first.addr.242 = getelementptr inbounds i32, ptr %a.bounds.slot.241, i32 0
  store i32 1, ptr %a1.first.addr.242
  %a1.last.addr.243 = getelementptr inbounds i32, ptr %a.bounds.slot.241, i32 1
  store i32 %t196, ptr %a1.last.addr.243
  %fat.data.244 = insertvalue {ptr, ptr} undef, ptr %a.data.239, 0
  %fat.245 = insertvalue {ptr, ptr} %fat.data.244, ptr %a.bounds.slot.241, 1
  store {ptr, ptr} %fat.245, ptr %formats_s12525
  ; [sparrow-postgres.adb:621:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t246 = add i32 0, 1
  %t247 = load i32, ptr %count_s12522, !range !7
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t246, %t247
  br i1 %Index.range.null, label %L837, label %L834, !prof !5  ; -> loop.exit / loop.init
L834:
  store i32 %t246, ptr %index_s12526
  %iteration.mark.249 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L835
L835:
  %t250 = load i32, ptr %index_s12526
  ; [sparrow-postgres.adb:622:13]
  ; IF statement
  ; -- evaluate condition
  %t251 = load i32, ptr %next_s12519, !range !10
  %t253 = load {ptr, ptr}, ptr %stream_s12518
  %a.bounds.254 = extractvalue {ptr, ptr} %t253, 1
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.254, i32 1
  %a1.last.256 = load i32, ptr %a1.last.addr.255
  %t257 = add i32 0, 3
  %t259 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.256, i32 %t257)
  %t260 = extractvalue {i32, i1} %t259, 0
  %t261 = extractvalue {i32, i1} %t259, 1
  br i1 %t261, label %L839, label %L840, !prof !0
L839:
  br label %L783  ; arithmetic overflow
L840:
  %t262 = icmp sgt i32 %t251, %t260
  %t263 = zext i1 %t262 to i8
  %t264 = icmp ne i8 %t263, 0
  br i1 %t264, label %L841, label %L842  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L841:
  ; [sparrow-postgres.adb:623:16]
  ; RETURN from Send_Execute
  ret void
L842:
  br label %L838
  ; -- END IF
L838:
  ; [sparrow-postgres.adb:625:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:626:16]
  ; CONST Length : i32
  ; apply Word (function)
  %t265 = load {ptr, ptr}, ptr %stream_s12518
  %t266 = load i32, ptr %next_s12519, !range !10
  %t267 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t265, i32 %t266)
  store i32 %t267, ptr %length_s12527
  ; [sparrow-postgres.adb:628:16]
  ; ASSIGN Next :=
  %t268 = load i32, ptr %next_s12519, !range !10
  %t269 = add i32 0, 4
  %t271 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t268, i32 %t269)
  %t272 = extractvalue {i32, i1} %t271, 0
  %t273 = extractvalue {i32, i1} %t271, 1
  br i1 %t273, label %L843, label %L844, !prof !0
L843:
  br label %L783  ; arithmetic overflow
L844:
  %t277 = icmp sge i32 %t272, 1
  %t278 = icmp sle i32 %t272, 2147483647
  %t279 = and i1 %t277, %t278
  br i1 %t279, label %L846, label %L845, !prof !1
L845:
  br label %L783  ; bound check
L846:
  store i32 %t272, ptr %next_s12519  ; assignment
  ; [sparrow-postgres.adb:629:16]
  ; IF statement
  ; -- evaluate condition
  %t280 = load i32, ptr %length_s12527
  %t281 = add i64 0, 4294967295
  %t283 = zext i32 %t280 to i64
  %t282 = icmp ne i64 %t283, %t281
  %t284 = zext i1 %t282 to i8
  %t285 = icmp ne i8 %t284, 0
  br i1 %t285, label %L848, label %L849  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L848:
  ; [sparrow-postgres.adb:630:19]
  ; IF statement
  ; -- evaluate condition
  %t286 = load i32, ptr %length_s12527
  ; apply Unsigned_32 (type conversion)
  %t288 = load {ptr, ptr}, ptr %stream_s12518
  %a.bounds.289 = extractvalue {ptr, ptr} %t288, 1
  %a1.last.addr.290 = getelementptr inbounds i32, ptr %a.bounds.289, i32 1
  %a1.last.291 = load i32, ptr %a1.last.addr.290
  %t292 = load i32, ptr %next_s12519, !range !10
  %t294 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.291, i32 %t292)
  %t295 = extractvalue {i32, i1} %t294, 0
  %t296 = extractvalue {i32, i1} %t294, 1
  br i1 %t296, label %L851, label %L852, !prof !0
L851:
  br label %L783  ; arithmetic overflow
L852:
  %t297 = add i32 0, 1
  %t299 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t295, i32 %t297)
  %t300 = extractvalue {i32, i1} %t299, 0
  %t301 = extractvalue {i32, i1} %t299, 1
  br i1 %t301, label %L853, label %L854, !prof !0
L853:
  br label %L783  ; arithmetic overflow
L854:
  %t304 = icmp uge i32 %t300, 0
  %t305 = icmp sge i32 %t300, 0
  %t306 = and i1 %t305, %t304
  %t307 = icmp ule i32 %t300, 4294967295
  %t308 = and i1 %t306, %t307
  br i1 %t308, label %L856, label %L855, !prof !1
L855:
  br label %L783  ; bound check
L856:
  %t309 = icmp ugt i32 %t286, %t300
  %t310 = zext i1 %t309 to i8
  %t311 = icmp ne i8 %t310, 0
  br i1 %t311, label %L857, label %L858  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L857:
  ; [sparrow-postgres.adb:631:22]
  ; RETURN from Send_Execute
  ret void
L858:
  br label %L850
  ; -- END IF
L850:
  ; [sparrow-postgres.adb:633:19]
  ; ASSIGN indexed/slice :=
  %t312 = load {ptr, ptr}, ptr %lengths_s12524
  %a.data.313 = extractvalue {ptr, ptr} %t312, 0
  %a.bounds.314 = extractvalue {ptr, ptr} %t312, 1
  %a1.first.addr.315 = getelementptr inbounds i32, ptr %a.bounds.314, i32 0
  %a1.first.316 = load i32, ptr %a1.first.addr.315
  %a1.last.addr.317 = getelementptr inbounds i32, ptr %a.bounds.314, i32 1
  %a1.last.318 = load i32, ptr %a1.last.addr.317
  %t319 = load i32, ptr %index_s12526, !range !7
  %a.last.320 = sext i32 %t319 to i64
  %t321 = sext i32 %a1.first.316 to i64
  %t322 = sext i32 %a1.last.318 to i64
  %index.offset.323 = sub i64 %a.last.320, %t321  ; index - first
  %t324 = sub i64 %t322, %t321
  %t325 = add i64 %t324, 1
  %t326 = icmp slt i64 %t325, 1
  %index.room.327 = select i1 %t326, i64 0, i64 %t325  ; the elements
  %index.outside.328 = icmp uge i64 %index.offset.323, %index.room.327
  br i1 %index.outside.328, label %L859, label %L860, !prof !0
L859:
  br label %L783  ; index check failed
L860:
  %t329 = sext i32 %t319 to i64
  %t330 = sext i32 %a1.first.316 to i64
  %elt.offset.331 = sub nsw i64 %t329, %t330  ; index - A'FIRST
  %a.elt.addr.332 = getelementptr inbounds i32, ptr %a.data.313, i64 %elt.offset.331  ; &A (I)
  ; apply int (type conversion)
  %t333 = load i32, ptr %length_s12527
  %t336 = zext i32 %t333 to i64
  %t337 = sext i32 -2147483648 to i64
  %t338 = sext i32 2147483647 to i64
  %t339 = icmp sge i64 %t336, %t337
  %t340 = icmp sle i64 %t336, %t338
  %t341 = and i1 %t339, %t340
  br i1 %t341, label %L862, label %L861, !prof !1
L861:
  br label %L783  ; bound check
L862:
  ; bound check omitted: the operands confine the value to int
  store i32 %t333, ptr %a.elt.addr.332  ; assignment
  ; [sparrow-postgres.adb:634:19]
  ; ASSIGN indexed/slice :=
  %t342 = load {ptr, ptr}, ptr %values_s12523
  %a.data.343 = extractvalue {ptr, ptr} %t342, 0
  %a.bounds.344 = extractvalue {ptr, ptr} %t342, 1
  %a1.first.addr.345 = getelementptr inbounds i32, ptr %a.bounds.344, i32 0
  %a1.first.346 = load i32, ptr %a1.first.addr.345
  %a1.last.addr.347 = getelementptr inbounds i32, ptr %a.bounds.344, i32 1
  %a1.last.348 = load i32, ptr %a1.last.addr.347
  %t349 = load i32, ptr %index_s12526, !range !7
  %a.last.350 = sext i32 %t349 to i64
  %t351 = sext i32 %a1.first.346 to i64
  %t352 = sext i32 %a1.last.348 to i64
  %index.offset.353 = sub i64 %a.last.350, %t351  ; index - first
  %t354 = sub i64 %t352, %t351
  %t355 = add i64 %t354, 1
  %t356 = icmp slt i64 %t355, 1
  %index.room.357 = select i1 %t356, i64 0, i64 %t355  ; the elements
  %index.outside.358 = icmp uge i64 %index.offset.353, %index.room.357
  br i1 %index.outside.358, label %L863, label %L864, !prof !0
L863:
  br label %L783  ; index check failed
L864:
  %t359 = sext i32 %t349 to i64
  %t360 = sext i32 %a1.first.346 to i64
  %elt.offset.361 = sub nsw i64 %t359, %t360  ; index - A'FIRST
  %a.elt.addr.362 = getelementptr inbounds i64, ptr %a.data.343, i64 %elt.offset.361  ; &A (I)
  ; [sparrow-postgres.adb:634:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t363 = load i32, ptr %next_s12519, !range !10
  %t365 = load {ptr, ptr}, ptr %stream_s12518
  %a.bounds.366 = extractvalue {ptr, ptr} %t365, 1
  %a1.last.addr.367 = getelementptr inbounds i32, ptr %a.bounds.366, i32 1
  %a1.last.368 = load i32, ptr %a1.last.addr.367
  %t369 = icmp sle i32 %t363, %a1.last.368
  %t370 = zext i1 %t369 to i8
  %t371 = icmp ne i8 %t370, 0
  br i1 %t371, label %L866, label %L867  ; IF expression condition
L866:
  %t373 = load {ptr, ptr}, ptr %stream_s12518
  %a.data.374 = extractvalue {ptr, ptr} %t373, 0
  %a.bounds.375 = extractvalue {ptr, ptr} %t373, 1
  %a1.first.addr.376 = getelementptr inbounds i32, ptr %a.bounds.375, i32 0
  %a1.first.377 = load i32, ptr %a1.first.addr.376
  %a1.last.addr.378 = getelementptr inbounds i32, ptr %a.bounds.375, i32 1
  %a1.last.379 = load i32, ptr %a1.last.addr.378
  %t380 = load i32, ptr %next_s12519, !range !10
  %a.last.381 = sext i32 %t380 to i64
  %t382 = sext i32 %a1.first.377 to i64
  %t383 = sext i32 %a1.last.379 to i64
  %index.offset.384 = sub i64 %a.last.381, %t382  ; index - first
  %t385 = sub i64 %t383, %t382
  %t386 = add i64 %t385, 1
  %t387 = icmp slt i64 %t386, 1
  %index.room.388 = select i1 %t387, i64 0, i64 %t386  ; the elements
  %index.outside.389 = icmp uge i64 %index.offset.384, %index.room.388
  br i1 %index.outside.389, label %L868, label %L869, !prof !0
L868:
  br label %L783  ; index check failed
L869:
  %t390 = sext i32 %t380 to i64
  %t391 = sext i32 %a1.first.377 to i64
  %elt.offset.392 = sub nsw i64 %t390, %t391  ; index - A'FIRST
  %a.elt.addr.393 = getelementptr inbounds i8, ptr %a.data.374, i64 %elt.offset.392  ; &A (I)
  %t372 = ptrtoint ptr %a.elt.addr.393 to i64  ; 'ADDRESS (component)
  br label %L870
L870:
  br label %L865
L867:
  %t395 = load {ptr, ptr}, ptr %stream_s12518
  %a.data.396 = extractvalue {ptr, ptr} %t395, 0
  %t394 = ptrtoint ptr %a.data.396 to i64  ; 'ADDRESS (array data)
  br label %L871
L871:
  br label %L865
L865:
  %t397 = phi i64 [ %t372, %L870 ], [ %t394, %L871 ]
  store i64 %t397, ptr %a.elt.addr.362  ; assignment
  ; [sparrow-postgres.adb:635:19]
  ; ASSIGN Next :=
  %t398 = load i32, ptr %next_s12519, !range !10
  ; apply NATURAL (type conversion)
  %t399 = load i32, ptr %length_s12527
  %t402 = zext i32 %t399 to i64
  %t403 = sext i32 0 to i64
  %t404 = sext i32 2147483647 to i64
  %t405 = icmp sge i64 %t402, %t403
  %t406 = icmp sle i64 %t402, %t404
  %t407 = and i1 %t405, %t406
  br i1 %t407, label %L873, label %L872, !prof !1
L872:
  br label %L783  ; bound check
L873:
  %t409 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t398, i32 %t399)
  %t410 = extractvalue {i32, i1} %t409, 0
  %t411 = extractvalue {i32, i1} %t409, 1
  br i1 %t411, label %L874, label %L875, !prof !0
L874:
  br label %L783  ; arithmetic overflow
L875:
  %t415 = icmp sge i32 %t410, 1
  %t416 = icmp sle i32 %t410, 2147483647
  %t417 = and i1 %t415, %t416
  br i1 %t417, label %L877, label %L876, !prof !1
L876:
  br label %L783  ; bound check
L877:
  store i32 %t410, ptr %next_s12519  ; assignment
  br label %L847
L849:
  br label %L847
  ; -- END IF
L847:
  br label %L836
L836:
  %Index.at.last = icmp eq i32 %t250, %t247
  br i1 %Index.at.last, label %L837, label %L878  ; -> loop.exit / loop.inc
L878:
  %t419 = add nsw i32 %t250, 1
  store i32 %t419, ptr %index_s12526
  br label %L835
L837:
  ; [sparrow-postgres.adb:639:10]
  ; ASSIGN Sent :=
  ; apply PQsendQueryPrepared (function)
  %t421 = getelementptr i8, ptr %this_s12517, i64 0  ; field
  %t422 = load i64, ptr %t421  ; .Handle
  %t424 = load {ptr, ptr}, ptr %stream_s12518
  %a.data.425 = extractvalue {ptr, ptr} %t424, 0
  %a.bounds.426 = extractvalue {ptr, ptr} %t424, 1
  %a1.first.addr.427 = getelementptr inbounds i32, ptr %a.bounds.426, i32 0
  %a1.first.428 = load i32, ptr %a1.first.addr.427
  %a1.last.addr.429 = getelementptr inbounds i32, ptr %a.bounds.426, i32 1
  %a1.last.430 = load i32, ptr %a1.last.addr.429
  %t431 = load i32, ptr %name_first_s12521, !range !10
  %a.last.432 = sext i32 %t431 to i64
  %t433 = sext i32 %a1.first.428 to i64
  %t434 = sext i32 %a1.last.430 to i64
  %index.offset.435 = sub i64 %a.last.432, %t433  ; index - first
  %t436 = sub i64 %t434, %t433
  %t437 = add i64 %t436, 1
  %t438 = icmp slt i64 %t437, 1
  %index.room.439 = select i1 %t438, i64 0, i64 %t437  ; the elements
  %index.outside.440 = icmp uge i64 %index.offset.435, %index.room.439
  br i1 %index.outside.440, label %L879, label %L880, !prof !0
L879:
  br label %L783  ; index check failed
L880:
  %t441 = sext i32 %t431 to i64
  %t442 = sext i32 %a1.first.428 to i64
  %elt.offset.443 = sub nsw i64 %t441, %t442  ; index - A'FIRST
  %a.elt.addr.444 = getelementptr inbounds i8, ptr %a.data.425, i64 %elt.offset.443  ; &A (I)
  %t423 = ptrtoint ptr %a.elt.addr.444 to i64  ; 'ADDRESS (component)
  ; apply int (type conversion)
  %t445 = load i32, ptr %count_s12522, !range !7
  ; bound check omitted: the operands confine the value to int
  %t447 = load {ptr, ptr}, ptr %values_s12523
  %a.data.448 = extractvalue {ptr, ptr} %t447, 0
  %t446 = ptrtoint ptr %a.data.448 to i64  ; 'ADDRESS (array data)
  %t450 = load {ptr, ptr}, ptr %lengths_s12524
  %a.data.451 = extractvalue {ptr, ptr} %t450, 0
  %t449 = ptrtoint ptr %a.data.451 to i64  ; 'ADDRESS (array data)
  %t453 = load {ptr, ptr}, ptr %formats_s12525
  %a.data.454 = extractvalue {ptr, ptr} %t453, 0
  %t452 = ptrtoint ptr %a.data.454 to i64  ; 'ADDRESS (array data)
  %t456 = call i32 @sparrow__postgres__pqsendqueryprepared_s2801304596(i64 %t422, i64 %t423, i32 %t445, i64 %t446, i64 %t449, i64 %t452, i32 1)
  %t457 = add i32 0, 1
  %t458 = icmp eq i32 %t456, %t457
  %t459 = zext i1 %t458 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t459, ptr %sent_s12520  ; assignment
  ; [sparrow-postgres.adb:641:10]
  ; IF statement
  ; -- evaluate condition
  %t461 = load i8, ptr %sent_s12520, !range !8
  %t463 = icmp ne i8 %t461, 0
  %t464 = xor i1 %t463, 1
  %t462 = zext i1 %t464 to i8
  %t465 = icmp ne i8 %t462, 0
  br i1 %t465, label %L882, label %L883  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L882:
  ; [sparrow-postgres.adb:642:13]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t467 = getelementptr [4 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.468 = insertvalue {ptr, ptr} undef, ptr %t467, 0
  %fat.469 = insertvalue {ptr, ptr} %fat.data.468, ptr @.bnd44, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12517, {ptr, ptr} %fat.469)
  br label %L881
L883:
  br label %L881
  ; -- END IF
L881:
  ret void
}


; ============================================================
; PROCEDURE Flush
  ; [sparrow-postgres.adb:647:4]
; ============================================================
define void @sparrow__postgres__flush_s2757904373(ptr nonnull noalias dereferenceable(643) %p0) {
entry:
  %next_s12529 = alloca i32
  %sent_s12530 = alloca i8, align 4
  %stream__renamed_addr_s12531 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t90 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %t141 = alloca i32  ; copy-in/copy-out temp
  %t144 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L885, label %L884, !prof !1  ; stack extent probe
L884:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L885
L885:
  %this_s12528 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:648:7]
  ; VAR Next : i32
  %t5 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t5, ptr %next_s12529
  ; [sparrow-postgres.adb:649:7]
  ; VAR Sent : i8
  ; [sparrow-postgres.adb:651:7]
  ; CALL Require_Connection
  ; apply Require_Connection (procedure)
  call void @sparrow__postgres__require_connection_s2757904373(ptr %this_s12528)
  ; [sparrow-postgres.adb:652:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12528, i64 8  ; field
  %t9 = getelementptr i8, ptr %t8, i64 20  ; field
  %t10 = load i8, ptr %t9  ; .Overflowed
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check889
Lorelse_check889:
  br i1 %t11, label %Lorelse_done888, label %Lorelse_right887
Lorelse_right887:
  %t13 = getelementptr i8, ptr %this_s12528, i64 74  ; field
  %t14 = load i32, ptr %t13  ; .Parameters_Missing
  %t15 = add i32 0, 0
  %t16 = icmp ne i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_merge890
Lorelse_merge890:
  br label %Lorelse_done888
Lorelse_done888:
  %t19 = phi i1 [ true, %Lorelse_check889 ], [ %t18, %Lorelse_merge890 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_check893
Lorelse_check893:
  br i1 %t21, label %Lorelse_done892, label %Lorelse_right891
Lorelse_right891:
  %t23 = getelementptr i8, ptr %this_s12528, i64 102  ; field
  %t24 = load i32, ptr %t23  ; .Elements_Missing
  %t25 = add i32 0, 0
  %t26 = icmp ne i32 %t24, %t25
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br label %Lorelse_merge894
Lorelse_merge894:
  br label %Lorelse_done892
Lorelse_done892:
  %t29 = phi i1 [ true, %Lorelse_check893 ], [ %t28, %Lorelse_merge894 ]
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L895, label %L896  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L895:
  ; [sparrow-postgres.adb:653:10]
  ; CALL Discard_Unsent
  ; apply Discard_Unsent (procedure)
  call void @sparrow__postgres__discard_unsent_s2757904373(ptr %this_s12528)
  ; [sparrow-postgres.adb:654:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t34 = getelementptr [89 x i8], ptr @.str31, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t34, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd45, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12528, {ptr, ptr} %fat)
  br label %L886
L896:
  br label %L886
  ; -- END IF
L886:
  ; [sparrow-postgres.adb:656:7]
  ; IF statement
  ; -- evaluate condition
  %t38 = getelementptr i8, ptr %this_s12528, i64 8  ; field
  %t39 = getelementptr i8, ptr %t38, i64 16  ; field
  %t40 = load i32, ptr %t39  ; .Length
  %t41 = add i32 0, 0
  %t42 = icmp eq i32 %t40, %t41
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L898, label %L899  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L898:
  ; [sparrow-postgres.adb:657:10]
  ; RETURN from Flush
  ret void
L899:
  br label %L897
  ; -- END IF
L897:
  ; [sparrow-postgres.adb:659:7]
  ; IF statement
  ; -- evaluate condition
  ; apply PQenterPipelineMode (function)
  %t46 = getelementptr i8, ptr %this_s12528, i64 0  ; field
  %t47 = load i64, ptr %t46  ; .Handle
  %t48 = call i32 @sparrow__postgres__pqenterpipelinemode_s2296585664(i64 %t47)
  %t49 = add i32 0, 1
  %t50 = icmp ne i32 %t48, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L901, label %L902  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L901:
  ; [sparrow-postgres.adb:660:10]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t54 = getelementptr [13 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr @.bnd46, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12528, {ptr, ptr} %fat.56)
  br label %L900
L902:
  br label %L900
  ; -- END IF
L900:
  ; [sparrow-postgres.adb:663:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t58 = getelementptr i8, ptr %this_s12528, i64 8  ; field
  %t59 = getelementptr i8, ptr %t58, i64 0  ; field
  %t60 = load {ptr, ptr}, ptr %t59  ; .Data
  %a.data = extractvalue {ptr, ptr} %t60, 0
  %a.bounds = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t67 = icmp eq ptr %a.data, null
  br i1 %t67, label %L903, label %L904, !prof !0
L903:
  br label %L905
L905:
  %t68 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t68)  ; access check (null dereference)
  unreachable
L904:
  %t69 = add i32 0, 1
  %t71 = getelementptr i8, ptr %this_s12528, i64 8  ; field
  %t72 = getelementptr i8, ptr %t71, i64 16  ; field
  %t73 = load i32, ptr %t72  ; .Length
  %t74 = icmp slt i32 %t69, %a1.first
  %t75 = icmp sgt i32 %t69, %a1.last
  %t76 = or i1 %t74, %t75
  %t77 = icmp slt i32 %t73, %a1.first
  %t78 = or i1 %t76, %t77
  %t79 = icmp sgt i32 %t73, %a1.last
  %t80 = or i1 %t78, %t79
  %t81 = icmp sle i32 %t69, %t73
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L906, label %L907, !prof !0
L906:
  br label %L905  ; slice bound outside array
L907:
  %t83 = sub i32 %t69, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t83  ; &A (slice'FIRST)
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t69, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t73, ptr %a1.last.addr.87
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.89, ptr %t90
  store ptr %t90, ptr %stream__renamed_addr_s12531
  ; [sparrow-postgres.adb:666:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L908
  ; -- loop header (L908)
L908:
  ; -- WHILE condition
  %t92 = load i32, ptr %next_s12529
  %t94 = load ptr, ptr %stream__renamed_addr_s12531  ; renamed address
  %fat.95 = load {ptr, ptr}, ptr %t94
  %a.bounds.96 = extractvalue {ptr, ptr} %fat.95, 1
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = icmp sle i32 %t92, %a1.last.98
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br i1 %t101, label %L909, label %L910  ; WHILE cond -> body/exit
  ; -- loop body (L909)
L909:
  ; [sparrow-postgres.adb:667:13]
  ; CASE statement
  ; -- evaluate selector expression
  ; apply Stream (symbol)
  %t102 = load ptr, ptr %stream__renamed_addr_s12531  ; renamed address
  %fat.103 = load {ptr, ptr}, ptr %t102
  %a.data.104 = extractvalue {ptr, ptr} %fat.103, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %fat.103, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t110 = load i32, ptr %next_s12529
  %a.last = sext i32 %t110 to i64
  %t112 = sext i32 %a1.first.107 to i64
  %t113 = sext i32 %a1.last.109 to i64
  %index.offset = sub i64 %a.last, %t112  ; index - first
  %t115 = sub i64 %t113, %t112
  %t116 = add i64 %t115, 1
  %t117 = icmp slt i64 %t116, 1
  %index.room = select i1 %t117, i64 0, i64 %t116  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L911, label %L912, !prof !0
L911:
  br label %L905  ; index check failed
L912:
  %t120 = sext i32 %t110 to i64
  %t121 = sext i32 %a1.first.107 to i64
  %elt.offset = sub nsw i64 %t120, %t121  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.104, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %a.elt, label %L916 [ i8 69, label %L914 i8 83, label %L915 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L914)
L914:
  ; [sparrow-postgres.adb:669:19]
  ; ASSIGN Next :=
  %t125 = load i32, ptr %next_s12529
  %t126 = add i32 0, 1
  %t128 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t125, i32 %t126)
  %t129 = extractvalue {i32, i1} %t128, 0
  %t130 = extractvalue {i32, i1} %t128, 1
  br i1 %t130, label %L917, label %L918, !prof !0
L917:
  br label %L905  ; arithmetic overflow
L918:
  %t134 = icmp sge i32 %t129, 1
  %t135 = icmp sle i32 %t129, 2147483647
  %t136 = and i1 %t134, %t135
  br i1 %t136, label %L920, label %L919, !prof !1
L919:
  br label %L905  ; bound check
L920:
  store i32 %t129, ptr %next_s12529  ; assignment
  ; [sparrow-postgres.adb:670:19]
  ; CALL Send_Execute
  ; apply Send_Execute (procedure)
  %t138 = load ptr, ptr %stream__renamed_addr_s12531  ; renamed address
  %fat.139 = load {ptr, ptr}, ptr %t138
  %t142 = load i32, ptr %next_s12529
  store i32 %t142, ptr %t141  ; copy-in
  %t145 = load i8, ptr %sent_s12530
  store i8 %t145, ptr %t144  ; copy-in
  call void @sparrow__postgres__send_execute_s3927641191(ptr %this_s12528, {ptr, ptr} %fat.139, ptr %t141, ptr %t144)
  %t146 = load i32, ptr %t141  ; copy-out
  %t149 = icmp sge i32 %t146, 1
  %t150 = icmp sle i32 %t146, 2147483647
  %t151 = and i1 %t149, %t150
  br i1 %t151, label %L922, label %L921, !prof !1
L921:
  br label %L905  ; bound check
L922:
  store i32 %t146, ptr %next_s12529  ; OUT param copy-back
  %t152 = load i8, ptr %t144  ; copy-out
  %t155 = sext i8 %t152 to i32
  %t156 = icmp sge i32 %t155, 0
  %t157 = icmp sle i32 %t155, 1
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L924, label %L923, !prof !1
L923:
  br label %L905  ; bound check
L924:
  store i8 %t152, ptr %sent_s12530  ; OUT param copy-back
  ; [sparrow-postgres.adb:671:19]
  ; IF statement
  ; -- evaluate condition
  %t159 = load i8, ptr %sent_s12530
  %t161 = icmp ne i8 %t159, 0
  %t162 = xor i1 %t161, 1
  %t160 = zext i1 %t162 to i8
  %t163 = icmp ne i8 %t160, 0
  br i1 %t163, label %L926, label %L927  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L926:
  ; [sparrow-postgres.adb:672:22]
  ; CALL Discard_Unsent
  ; apply Discard_Unsent (procedure)
  call void @sparrow__postgres__discard_unsent_s2757904373(ptr %this_s12528)
  ; [sparrow-postgres.adb:673:22]
  ; CALL Fail
  ; apply Fail (procedure)
  %t166 = getelementptr [18 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %t166, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr @.bnd47, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12528, {ptr, ptr} %fat.168)
  br label %L925
L927:
  br label %L925
  ; -- END IF
L925:
  br label %L913
  ; -- alternative #2 body (L915)
L915:
  ; [sparrow-postgres.adb:676:19]
  ; ASSIGN Next :=
  %t169 = load i32, ptr %next_s12529
  %t170 = add i32 0, 1
  %t172 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t169, i32 %t170)
  %t173 = extractvalue {i32, i1} %t172, 0
  %t174 = extractvalue {i32, i1} %t172, 1
  br i1 %t174, label %L928, label %L929, !prof !0
L928:
  br label %L905  ; arithmetic overflow
L929:
  %t178 = icmp sge i32 %t173, 1
  %t179 = icmp sle i32 %t173, 2147483647
  %t180 = and i1 %t178, %t179
  br i1 %t180, label %L931, label %L930, !prof !1
L930:
  br label %L905  ; bound check
L931:
  store i32 %t173, ptr %next_s12529  ; assignment
  ; [sparrow-postgres.adb:677:19]
  ; IF statement
  ; -- evaluate condition
  ; apply PQpipelineSync (function)
  %t182 = getelementptr i8, ptr %this_s12528, i64 0  ; field
  %t183 = load i64, ptr %t182  ; .Handle
  %t184 = call i32 @sparrow__postgres__pqpipelinesync_s2296585664(i64 %t183)
  %t185 = add i32 0, 1
  %t186 = icmp ne i32 %t184, %t185
  %t187 = zext i1 %t186 to i8
  %t188 = icmp ne i8 %t187, 0
  br i1 %t188, label %L933, label %L934  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L933:
  ; [sparrow-postgres.adb:678:22]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t190 = getelementptr [4 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %t190, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr @.bnd48, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12528, {ptr, ptr} %fat.192)
  br label %L932
L934:
  br label %L932
  ; -- END IF
L932:
  br label %L913
  ; -- alternative #3 body (L916)
L916:
  ; [sparrow-postgres.adb:681:19]
  ; CALL Discard_Unsent
  ; apply Discard_Unsent (procedure)
  call void @sparrow__postgres__discard_unsent_s2757904373(ptr %this_s12528)
  ; [sparrow-postgres.adb:682:19]
  ; CALL Fail
  ; apply Fail (procedure)
  %t195 = getelementptr [18 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.196 = insertvalue {ptr, ptr} undef, ptr %t195, 0
  %fat.197 = insertvalue {ptr, ptr} %fat.data.196, ptr @.bnd49, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12528, {ptr, ptr} %fat.197)
  br label %L913
  ; -- END CASE (L913)
L913:
  ; -- back to loop header
  br label %L908
  ; -- END LOOP (L910)
L910:
  ; [sparrow-postgres.adb:686:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t199 = getelementptr i8, ptr %this_s12528, i64 8  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t199)
  ; [sparrow-postgres.adb:687:7]
  ; IF statement
  ; -- evaluate condition
  ; apply PQflush (function)
  %t201 = getelementptr i8, ptr %this_s12528, i64 0  ; field
  %t202 = load i64, ptr %t201  ; .Handle
  %t203 = call i32 @sparrow__postgres__pqflush_s2296585664(i64 %t202)
  %t204 = add i32 0, 0
  %t205 = icmp ne i32 %t203, %t204
  %t206 = zext i1 %t205 to i8
  %t207 = icmp ne i8 %t206, 0
  br i1 %t207, label %L936, label %L937  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L936:
  ; [sparrow-postgres.adb:688:10]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t209 = getelementptr [4 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.210 = insertvalue {ptr, ptr} undef, ptr %t209, 0
  %fat.211 = insertvalue {ptr, ptr} %fat.data.210, ptr @.bnd50, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12528, {ptr, ptr} %fat.211)
  br label %L935
L937:
  br label %L935
  ; -- END IF
L935:
  ret void
}


; ============================================================
; PROCEDURE Add_Field
  ; [sparrow-postgres.adb:696:4]
; ============================================================
define void @sparrow__postgres__add_field_s2909021430(ptr nonnull noalias %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, ptr nonnull readonly nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %larger_s12538 = alloca {ptr, ptr}
  %t75 = alloca i32
  %t85 = alloca i64  ; element index
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %fields_s12534 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %count_s12535 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %item_s12536 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %added_s12537 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:698:7]
  ; ASSIGN Added :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %added_s12537  ; assignment
  ; [sparrow-postgres.adb:699:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %fields_s12534
  %t8 = inttoptr i64 0 to ptr
  %t10 = extractvalue {ptr, ptr} %t7, 0
  %t9 = icmp eq ptr %t10, %t8
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check943
Lorelse_check943:
  br i1 %t12, label %Lorelse_done942, label %Lorelse_right941
Lorelse_right941:
  %t13 = load i32, ptr %count_s12535, !range !7
  %t15 = load {ptr, ptr}, ptr %fields_s12534
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %t17 = icmp eq ptr %a.data, null
  br i1 %t17, label %L944, label %L945, !prof !0
L944:
  br label %L946
L946:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; access-to-object attribute prefix is null
  unreachable
L945:
  %t19 = load {ptr, ptr}, ptr %fields_s12534
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = icmp eq i32 %t13, %a1.last
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Lorelse_merge947
Lorelse_merge947:
  br label %Lorelse_done942
Lorelse_done942:
  %t26 = phi i1 [ true, %Lorelse_check943 ], [ %t25, %Lorelse_merge947 ]
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L948, label %L949  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L948:
  ; [sparrow-postgres.adb:700:10]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i32, ptr %count_s12535, !range !7
  %t31 = icmp sge i32 %t29, 67108864
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L951, label %L952  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L951:
  ; [sparrow-postgres.adb:701:13]
  ; RETURN from Add_Field
  ret void
L952:
  br label %L950
  ; -- END IF
L950:
  ; [sparrow-postgres.adb:703:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:704:13]
  ; CONST Larger : {ptr, ptr}
  ; [sparrow-postgres.adb:705:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t35 = load {ptr, ptr}, ptr %fields_s12534
  %t36 = inttoptr i64 0 to ptr
  %t38 = extractvalue {ptr, ptr} %t35, 0
  %t37 = icmp eq ptr %t38, %t36
  %t39 = zext i1 %t37 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L954, label %L955  ; IF expression condition
L954:
  %t41 = add i32 0, 4096
  br label %L956
L956:
  br label %L953
L955:
  %t42 = add i32 0, 2
  %t43 = load i32, ptr %count_s12535, !range !7
  %t45 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t42, i32 %t43)
  %t46 = extractvalue {i32, i1} %t45, 0
  %t47 = extractvalue {i32, i1} %t45, 1
  br i1 %t47, label %L957, label %L958, !prof !0
L957:
  br label %L946  ; arithmetic overflow
L958:
  %t48 = add i32 0, 1
  %t50 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t46, i32 %t48)
  %t51 = extractvalue {i32, i1} %t50, 0
  %t52 = extractvalue {i32, i1} %t50, 1
  br i1 %t52, label %L959, label %L960, !prof !0
L959:
  br label %L946  ; arithmetic overflow
L960:
  br label %L961
L961:
  br label %L953
L953:
  %t53 = phi i32 [ %t41, %L956 ], [ %t51, %L961 ]
  %t54 = sext i32 1 to i64
  %t55 = sext i32 %t53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = mul i64 %t59, 8
  %t61 = icmp slt i64 %t60, 0
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = icmp ugt i64 %t62, 2147483647
  br i1 %t63, label %L962, label %L963, !prof !0
L962:
  br label %L964
L964:
  %t64 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t64)  ; aggregate size exceeds INTEGER range
  unreachable
L963:
  %t65 = add i64 %t62, 8  ; the bounds lead the elements
  %t66 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__postgres__field_array_access, i64 %t65)  ; collection pool
  %t67 = getelementptr i8, ptr %t66, i64 8  ; past the bounds
  %t69 = icmp sgt i32 1, %t53
  br i1 %t69, label %L965, label %L966
L966:
  %t70 = icmp slt i32 1, 1
  br i1 %t70, label %L969, label %L967, !prof !0
L967:
  %t71 = icmp sgt i32 1, 2147483647
  br i1 %t71, label %L969, label %L968, !prof !0
L969:
  br label %L946  ; aggregate index subtype check
L968:
  %t72 = icmp slt i32 %t53, 1
  br i1 %t72, label %L972, label %L970, !prof !0
L970:
  %t73 = icmp sgt i32 %t53, 2147483647
  br i1 %t73, label %L972, label %L971, !prof !0
L972:
  br label %L946  ; aggregate index subtype check
L971:
  br label %L965
L965:
  %t76 = icmp sgt i32 1, %t53
  br i1 %t76, label %L976, label %L973, !prof !5  ; -> loop.exit / loop.init
L973:
  store i32 1, ptr %t75
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L974
L974:
  %t78 = load i32, ptr %t75
  %t79 = sub i32 %t78, 1
  %t80 = sext i32 %t79 to i64
  %t81 = mul i64 %t80, 8
  %t82 = getelementptr i8, ptr %t67, i64 %t81
  call void @llvm.memset.p0.i64(ptr %t82, i8 0, i64 8, i1 false)  ; array defaults
  %t87 = icmp uge i64 0, 1
  br i1 %t87, label %L980, label %L977, !prof !5  ; -> loop.exit / loop.init
L977:
  store i64 0, ptr %t85
  %iteration.mark.88 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L978
L978:
  %t89 = load i64, ptr %t85
  %t90 = mul i64 %t89, 8
  %t91 = getelementptr i8, ptr %t82, i64 %t90
  %t92 = add i32 0, 1
  %t95 = icmp sge i32 %t92, 1
  %t96 = icmp sle i32 %t92, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L982, label %L981, !prof !1
L981:
  br label %L946  ; bound check
L982:
  %t98 = getelementptr i8, ptr %t91, i64 0  ; Position default
  store i32 %t92, ptr %t98
  %t102 = icmp sge i32 -1, -1
  %t103 = icmp sle i32 -1, 2147483647
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L984, label %L983, !prof !1
L983:
  br label %L946  ; bound check
L984:
  %t105 = getelementptr i8, ptr %t91, i64 4  ; Length default
  store i32 -1, ptr %t105
  br label %L979
L979:
  %t106 = add nuw i64 %t89, 1
  store i64 %t106, ptr %t85
  %t107 = icmp ult i64 %t106, 1
  br i1 %t107, label %L978, label %L980
L980:
  br label %L975
L975:
  %t108 = icmp eq i32 %t78, %t53
  br i1 %t108, label %L976, label %L985  ; -> loop.exit / loop.inc
L985:
  %t109 = add nsw i32 %t78, 1
  store i32 %t109, ptr %t75
  br label %L974
L976:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t53, ptr %a1.last.addr.112
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t67, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.115 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %t120 = icmp sgt i32 %a1.first, %a1.last.119
  br i1 %t120, label %L986, label %L987
L987:
  %t123 = icmp sge i32 %a1.first, 1
  %t124 = icmp sle i32 %a1.first, 2147483647
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L989, label %L988, !prof !1
L988:
  br label %L946  ; bound check
L989:
  %t128 = icmp sge i32 %a1.last.119, 1
  %t129 = icmp sle i32 %a1.last.119, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L991, label %L990, !prof !1
L990:
  br label %L946  ; bound check
L991:
  br label %L986
L986:
  %t131 = sext i32 %a1.first to i64
  %t132 = sext i32 %a1.last.119 to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %t137 = mul i64 %t136, 8  ; * element size
  %t138 = getelementptr i8, ptr %t66, i64 8  ; past the bounds
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %t66, i32 0
  store i32 %a1.first, ptr %a1.first.addr.139
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %t66, i32 1
  store i32 %a1.last.119, ptr %a1.last.addr.140
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr %t66, 1
  store {ptr, ptr} %fat.142, ptr %larger_s12538
  ; [sparrow-postgres.adb:707:13]
  ; IF statement
  ; -- evaluate condition
  %t143 = load {ptr, ptr}, ptr %fields_s12534
  %t144 = inttoptr i64 0 to ptr
  %t146 = extractvalue {ptr, ptr} %t143, 0
  %t145 = icmp ne ptr %t146, %t144
  %t147 = zext i1 %t145 to i8
  %t148 = icmp ne i8 %t147, 0
  br i1 %t148, label %L993, label %L994  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L993:
  ; [sparrow-postgres.adb:708:16]
  ; ASSIGN indexed/slice :=
  %t149 = load {ptr, ptr}, ptr %larger_s12538
  %a.data.150 = extractvalue {ptr, ptr} %t149, 0
  %a.bounds.151 = extractvalue {ptr, ptr} %t149, 1
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 0
  %a1.first.153 = load i32, ptr %a1.first.addr.152
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = icmp eq ptr %a.data.150, null
  br i1 %t156, label %L995, label %L996, !prof !0
L995:
  br label %L946  ; access check (null dereference)
L996:
  %t157 = add i32 0, 1
  %t158 = load i32, ptr %count_s12535, !range !7
  %t159 = sext i32 %t157 to i64
  %t160 = sext i32 %t158 to i64
  %t161 = sext i32 %a1.first.153 to i64
  %t162 = sext i32 %a1.last.155 to i64
  %t163 = icmp slt i64 %t159, %t161
  %t164 = icmp sgt i64 %t159, %t162
  %t165 = or i1 %t163, %t164
  %t166 = icmp slt i64 %t160, %t161
  %t167 = or i1 %t165, %t166
  %t168 = icmp sgt i64 %t160, %t162
  %t169 = or i1 %t167, %t168
  %t170 = icmp sle i64 %t159, %t160
  %t171 = and i1 %t169, %t170
  br i1 %t171, label %L997, label %L998, !prof !0
L997:
  br label %L946  ; slice bound outside array
L998:
  %t172 = sub i64 %t159, %t161  ; slice start - array low
  %t173 = sext i64 %t159 to i128
  %t174 = sext i64 %t160 to i128
  %t175 = sub i128 %t174, %t173
  %t176 = add i128 %t175, 1
  %t177 = icmp sgt i128 %t173, %t174
  %t178 = select i1 %t177, i128 0, i128 %t176
  %t179 = trunc i128 %t178 to i64
  %t180 = load {ptr, ptr}, ptr %fields_s12534
  %a.data.181 = extractvalue {ptr, ptr} %t180, 0
  %a.bounds.182 = extractvalue {ptr, ptr} %t180, 1
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.182, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.182, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  %t187 = icmp eq ptr %a.data.181, null
  br i1 %t187, label %L999, label %L1000, !prof !0
L999:
  br label %L946  ; access check (null dereference)
L1000:
  %t188 = add i32 0, 1
  %t189 = load i32, ptr %count_s12535, !range !7
  %t190 = sext i32 %t188 to i64
  %t191 = sext i32 %t189 to i64
  %t192 = sext i32 %a1.first.184 to i64
  %t193 = sext i32 %a1.last.186 to i64
  %t194 = icmp slt i64 %t190, %t192
  %t195 = icmp sgt i64 %t190, %t193
  %t196 = or i1 %t194, %t195
  %t197 = icmp slt i64 %t191, %t192
  %t198 = or i1 %t196, %t197
  %t199 = icmp sgt i64 %t191, %t193
  %t200 = or i1 %t198, %t199
  %t201 = icmp sle i64 %t190, %t191
  %t202 = and i1 %t200, %t201
  br i1 %t202, label %L1001, label %L1002, !prof !0
L1001:
  br label %L946  ; slice bound outside array
L1002:
  %t203 = sub i64 %t190, %t192  ; slice start - array low
  %t204 = sext i64 %t190 to i128
  %t205 = sext i64 %t191 to i128
  %t206 = sub i128 %t205, %t204
  %t207 = add i128 %t206, 1
  %t208 = icmp sgt i128 %t204, %t205
  %t209 = select i1 %t208, i128 0, i128 %t207
  %t210 = trunc i128 %t209 to i64
  %t211 = icmp ne i64 %t210, %t179
  br i1 %t211, label %L1003, label %L1004, !prof !0
L1003:
  br label %L946  ; length check failed
L1004:
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr %a.data.150, i64 %t172  ; &A (component)
  %a.elt.addr.213 = getelementptr inbounds [8 x i8], ptr %a.data.181, i64 %t203  ; &A (component)
  %t214 = mul i64 %t179, 8  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.213, i64 %t214, i1 false)
  ; [sparrow-postgres.adb:709:16]
  ; CALL Free
  ; apply Free (procedure)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %fat.216 = load {ptr, ptr}, ptr %fields_s12534
  %a.data.217 = extractvalue {ptr, ptr} %fat.216, 0
  %t218 = icmp eq ptr %a.data.217, null
  br i1 %t218, label %L1005, label %L1006
L1006:
  %a.bounds.219 = extractvalue {ptr, ptr} %fat.216, 1
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.221 = load i32, ptr %a1.first.addr.220
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %t224 = sext i32 %a1.first.221 to i64
  %t225 = sext i32 %a1.last.223 to i64
  %t226 = sub i64 %t225, %t224
  %t227 = add i64 %t226, 1
  %t228 = icmp sgt i64 %t224, %t225
  %t229 = select i1 %t228, i64 0, i64 %t227
  %t230 = icmp slt i64 %t229, 0
  %t231 = select i1 %t230, i64 0, i64 %t229
  %t232 = mul i64 %t231, 8  ; * element size
  %t233 = add i64 %t232, 8  ; and the bounds before them
  call void @__ada_pool_free (ptr @__ada_pool.sparrow__postgres__field_array_access, ptr %a.bounds.219, i64 %t233)
  br label %L1005
L1005:
  store {ptr, ptr} zeroinitializer, ptr %fields_s12534
  br label %L992
L994:
  br label %L992
  ; -- END IF
L992:
  ; [sparrow-postgres.adb:711:13]
  ; ASSIGN Fields :=
  %t234 = load {ptr, ptr}, ptr %larger_s12538
  store {ptr, ptr} %t234, ptr %fields_s12534  ; assignment
  br label %L940
L949:
  br label %L940
  ; -- END IF
L940:
  ; [sparrow-postgres.adb:714:7]
  ; ASSIGN Count :=
  %t236 = load i32, ptr %count_s12535, !range !7
  %t237 = add i32 0, 1
  %t239 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t236, i32 %t237)
  %t240 = extractvalue {i32, i1} %t239, 0
  %t241 = extractvalue {i32, i1} %t239, 1
  br i1 %t241, label %L1007, label %L1008, !prof !0
L1007:
  br label %L946  ; arithmetic overflow
L1008:
  %t245 = icmp sge i32 %t240, 0
  %t246 = icmp sle i32 %t240, 2147483647
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L1010, label %L1009, !prof !1
L1009:
  br label %L946  ; bound check
L1010:
  store i32 %t240, ptr %count_s12535  ; assignment
  ; [sparrow-postgres.adb:715:7]
  ; ASSIGN indexed/slice :=
  %t248 = load {ptr, ptr}, ptr %fields_s12534
  %a.data.249 = extractvalue {ptr, ptr} %t248, 0
  %a.bounds.250 = extractvalue {ptr, ptr} %t248, 1
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.250, i32 0
  %a1.first.252 = load i32, ptr %a1.first.addr.251
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.250, i32 1
  %a1.last.254 = load i32, ptr %a1.last.addr.253
  %t255 = icmp eq ptr %a.data.249, null
  br i1 %t255, label %L1011, label %L1012, !prof !0
L1011:
  br label %L946  ; access check (null dereference)
L1012:
  %t256 = load i32, ptr %count_s12535, !range !7
  %a.last = sext i32 %t256 to i64
  %t258 = sext i32 %a1.first.252 to i64
  %t259 = sext i32 %a1.last.254 to i64
  %index.offset = sub i64 %a.last, %t258  ; index - first
  %t261 = sub i64 %t259, %t258
  %t262 = add i64 %t261, 1
  %t263 = icmp slt i64 %t262, 1
  %index.room = select i1 %t263, i64 0, i64 %t262  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1013, label %L1014, !prof !0
L1013:
  br label %L946  ; index check failed
L1014:
  %t266 = sext i32 %t256 to i64
  %t267 = sext i32 %a1.first.252 to i64
  %elt.offset = sub nsw i64 %t266, %t267  ; index - A'FIRST
  %a.elt.addr.269 = getelementptr inbounds [8 x i8], ptr %a.data.249, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.269, ptr %item_s12536, i64 8, i1 false)
  ; [sparrow-postgres.adb:716:7]
  ; ASSIGN Added :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %added_s12537  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Take_Rows
  ; [sparrow-postgres.adb:720:4]
; ============================================================
define void @sparrow__postgres__take_rows_s2252769884(ptr nonnull noalias dereferenceable(643) %p0, i64 %p1, ptr nonnull noalias nocapture dereferenceable(27) %p2) {
entry:
  %source_s12540 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %rows_s12542 = alloca i32
  %columns_s12543 = alloca i32
  %added_s12544 = alloca i8, align 4
  %column_s12545 = alloca i32  ; loop parameter
  %ss.mark.37 = alloca { ptr, i64, i64 }
  %ss.mark.39 = alloca { ptr, i64, i64 }
  %name_s12546 = alloca {ptr, ptr}
  %start_s12547 = alloca i32
  %t73 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t77 = alloca i32  ; copy-in/copy-out temp
  %t79 = alloca [8 x i8]  ; record aggregate
  %t103 = alloca i8  ; copy-in/copy-out temp
  %column_s12548 = alloca i32  ; loop parameter
  %start_s12549 = alloca i32
  %t172 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t176 = alloca i32  ; copy-in/copy-out temp
  %t178 = alloca [8 x i8]  ; record aggregate
  %t189 = alloca i8  ; copy-in/copy-out temp
  %row_s12550 = alloca i32  ; loop parameter
  %ss.mark.249 = alloca { ptr, i64, i64 }
  %column_s12551 = alloca i32  ; loop parameter
  %ss.mark.261 = alloca { ptr, i64, i64 }
  %t273 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t277 = alloca i32  ; copy-in/copy-out temp
  %t281 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.297 = alloca { ptr, i64, i64 }
  %length_s12552 = alloca i32
  %bytes_s12553 = alloca {ptr, ptr}
  %start_s12554 = alloca i32
  %t342 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t346 = alloca i32  ; copy-in/copy-out temp
  %t348 = alloca [8 x i8]  ; record aggregate
  %t354 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1016, label %L1015, !prof !1  ; stack extent probe
L1015:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1016
L1016:
  %this_s12539 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %source_s12540
  %result_s12541 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:721:7]
  ; CONST Rows : i32
  ; apply PQntuples (function)
  %t7 = load i64, ptr %source_s12540
  %t8 = call i32 @sparrow__postgres__pqntuples_s2296585664(i64 %t7)
  ; bound check omitted: the operands confine the value to int
  store i32 %t8, ptr %rows_s12542
  ; [sparrow-postgres.adb:722:7]
  ; CONST Columns : i32
  ; apply PQnfields (function)
  %t9 = load i64, ptr %source_s12540
  %t10 = call i32 @sparrow__postgres__pqnfields_s2296585664(i64 %t9)
  ; bound check omitted: the operands confine the value to int
  store i32 %t10, ptr %columns_s12543
  ; [sparrow-postgres.adb:723:7]
  ; VAR Added : i8
  ; [sparrow-postgres.adb:726:7]
  ; ASSIGN .First_Name :=
  %t12 = getelementptr i8, ptr %result_s12541, i64 22  ; field
  %t14 = getelementptr i8, ptr %this_s12539, i64 66  ; field
  %t15 = load i32, ptr %t14  ; .Field_Count
  %t16 = add i32 0, 1
  %t18 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t15, i32 %t16)
  %t19 = extractvalue {i32, i1} %t18, 0
  %t20 = extractvalue {i32, i1} %t18, 1
  br i1 %t20, label %L1017, label %L1018, !prof !0
L1017:
  br label %L1019
L1019:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; arithmetic overflow
  unreachable
L1018:
  %t24 = icmp sge i32 %t19, 0
  %t25 = icmp sle i32 %t19, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L1021, label %L1020, !prof !1
L1020:
  br label %L1019  ; bound check
L1021:
  store i32 %t19, ptr %t12  ; assignment
  ; [sparrow-postgres.adb:727:7]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t27 = add i32 0, 0
  %t28 = load i32, ptr %columns_s12543
  %t29 = add i32 0, 1
  %t31 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t28, i32 %t29)
  %t32 = extractvalue {i32, i1} %t31, 0
  %t33 = extractvalue {i32, i1} %t31, 1
  br i1 %t33, label %L1022, label %L1023, !prof !0
L1022:
  br label %L1019  ; arithmetic overflow
L1023:
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null = icmp sgt i32 %t27, %t32
  br i1 %Column.range.null, label %L1027, label %L1024, !prof !5  ; -> loop.exit / loop.init
L1024:
  store i32 %t27, ptr %column_s12545
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1025
L1025:
  %t36 = load i32, ptr %column_s12545
  %ss.mark.entry.38 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.38, ptr %ss.mark.37
  ; [sparrow-postgres.adb:728:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.40 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.40, ptr %ss.mark.39
  ; [sparrow-postgres.adb:729:13]
  ; CONST Name : {ptr, ptr}
  ; apply To_Ada (function)
  ; apply PQfname (function)
  %t41 = load i64, ptr %source_s12540
  %t42 = load i32, ptr %column_s12545
  %t43 = call i64 @sparrow__postgres__pqfname_s3292390774(i64 %t41, i32 %t42)
  %t44 = call {ptr, ptr} @sparrow__postgres__to_ada_s3378204429(i64 %t43)
  store {ptr, ptr} %t44, ptr %name_s12546  ; the object IS the result
  ; [sparrow-postgres.adb:730:13]
  ; CONST Start : i32
  %t46 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t47 = getelementptr i8, ptr %t46, i64 16  ; field
  %t48 = load i32, ptr %t47  ; .Length
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L1028, label %L1029, !prof !0
L1028:
  br label %L1019  ; arithmetic overflow
L1029:
  %t56 = icmp sge i32 %t52, 1
  %t57 = icmp sle i32 %t52, 2147483647
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L1031, label %L1030, !prof !1
L1030:
  br label %L1019  ; bound check
L1031:
  store i32 %t52, ptr %start_s12547
  ; [sparrow-postgres.adb:732:13]
  ; CALL Append
  ; apply Append (procedure)
  %t60 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t61 = load {ptr, ptr}, ptr %name_s12546
  call void @sparrow__buffers__append_s3228682939(ptr %t60, {ptr, ptr} %t61)
  ; [sparrow-postgres.adb:733:13]
  ; IF statement
  ; -- evaluate condition
  %t63 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t64 = getelementptr i8, ptr %t63, i64 20  ; field
  %t65 = load i8, ptr %t64  ; .Overflowed
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L1033, label %L1034  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1033:
  ; [sparrow-postgres.adb:734:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t68 = getelementptr [32 x i8], ptr @.str37, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd51, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12539, {ptr, ptr} %fat)
  br label %L1032
L1034:
  br label %L1032
  ; -- END IF
L1032:
  ; [sparrow-postgres.adb:736:13]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t72 = getelementptr i8, ptr %this_s12539, i64 50  ; field
  %t74 = load {ptr, ptr}, ptr %t72
  store {ptr, ptr} %t74, ptr %t73  ; copy-in
  %t76 = getelementptr i8, ptr %this_s12539, i64 66  ; field
  %t78 = load i32, ptr %t76
  store i32 %t78, ptr %t77  ; copy-in
  %t80 = getelementptr i8, ptr %t79, i64 0  ; field
  %t81 = load i32, ptr %start_s12547, !range !10
  store i32 %t81, ptr %t80
  %t82 = getelementptr i8, ptr %t79, i64 4  ; field
  %t84 = load {ptr, ptr}, ptr %name_s12546
  %a.bounds = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t90 = sext i32 %a1.first to i64
  %t91 = sext i32 %a1.last to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = trunc i64 %t95 to i32
  %t99 = icmp sge i32 %t96, -1
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L1036, label %L1035, !prof !1
L1035:
  br label %L1019  ; bound check
L1036:
  store i32 %t96, ptr %t82
  %t104 = load i8, ptr %added_s12544
  store i8 %t104, ptr %t103  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t73, ptr %t77, ptr %t79, ptr %t103)
  %t105 = load {ptr, ptr}, ptr %t73  ; copy-out
  store {ptr, ptr} %t105, ptr %t72  ; OUT param copy-back
  %t106 = load i32, ptr %t77  ; copy-out
  %t109 = icmp sge i32 %t106, 0
  %t110 = icmp sle i32 %t106, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L1038, label %L1037, !prof !1
L1037:
  br label %L1019  ; bound check
L1038:
  store i32 %t106, ptr %t76  ; OUT param copy-back
  %t112 = load i8, ptr %t103  ; copy-out
  %t115 = sext i8 %t112 to i32
  %t116 = icmp sge i32 %t115, 0
  %t117 = icmp sle i32 %t115, 1
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L1040, label %L1039, !prof !1
L1039:
  br label %L1019  ; bound check
L1040:
  store i8 %t112, ptr %added_s12544  ; OUT param copy-back
  ; [sparrow-postgres.adb:737:13]
  ; IF statement
  ; -- evaluate condition
  %t119 = load i8, ptr %added_s12544
  %t121 = icmp ne i8 %t119, 0
  %t122 = xor i1 %t121, 1
  %t120 = zext i1 %t122 to i8
  %t123 = icmp ne i8 %t120, 0
  br i1 %t123, label %L1042, label %L1043  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1042:
  ; [sparrow-postgres.adb:738:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t125 = getelementptr [30 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.126 = insertvalue {ptr, ptr} undef, ptr %t125, 0
  %fat.127 = insertvalue {ptr, ptr} %fat.data.126, ptr @.bnd52, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12539, {ptr, ptr} %fat.127)
  br label %L1041
L1043:
  br label %L1041
  ; -- END IF
L1041:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.39
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.129 = load { ptr, i64, i64 }, ptr %ss.mark.37
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.129)  ; secondary stack master left
  br label %L1026
L1026:
  %Column.at.last = icmp eq i32 %t36, %t32
  br i1 %Column.at.last, label %L1027, label %L1044  ; -> loop.exit / loop.inc
L1044:
  %t131 = add nsw i32 %t36, 1
  store i32 %t131, ptr %column_s12545
  br label %L1025
L1027:
  ; [sparrow-postgres.adb:742:7]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t132 = add i32 0, 0
  %t133 = load i32, ptr %columns_s12543
  %t134 = add i32 0, 1
  %t136 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t133, i32 %t134)
  %t137 = extractvalue {i32, i1} %t136, 0
  %t138 = extractvalue {i32, i1} %t136, 1
  br i1 %t138, label %L1045, label %L1046, !prof !0
L1045:
  br label %L1019  ; arithmetic overflow
L1046:
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null.139 = icmp sgt i32 %t132, %t137
  br i1 %Column.range.null.139, label %L1050, label %L1047, !prof !5  ; -> loop.exit / loop.init
L1047:
  store i32 %t132, ptr %column_s12548
  %iteration.mark.140 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1048
L1048:
  %t141 = load i32, ptr %column_s12548
  ; [sparrow-postgres.adb:743:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres.adb:744:13]
  ; CONST Start : i32
  %t143 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t144 = getelementptr i8, ptr %t143, i64 16  ; field
  %t145 = load i32, ptr %t144  ; .Length
  %t146 = add i32 0, 1
  %t148 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t145, i32 %t146)
  %t149 = extractvalue {i32, i1} %t148, 0
  %t150 = extractvalue {i32, i1} %t148, 1
  br i1 %t150, label %L1051, label %L1052, !prof !0
L1051:
  br label %L1019  ; arithmetic overflow
L1052:
  %t153 = icmp sge i32 %t149, 1
  %t154 = icmp sle i32 %t149, 2147483647
  %t155 = and i1 %t153, %t154
  br i1 %t155, label %L1054, label %L1053, !prof !1
L1053:
  br label %L1019  ; bound check
L1054:
  store i32 %t149, ptr %start_s12549
  ; [sparrow-postgres.adb:746:13]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t157 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  ; apply Unsigned_32 (type conversion)
  ; apply PQftype (function)
  %t158 = load i64, ptr %source_s12540
  %t159 = load i32, ptr %column_s12548
  %t160 = call i32 @sparrow__postgres__pqftype_s2986381035(i64 %t158, i32 %t159)
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %t157, i32 %t160)
  ; [sparrow-postgres.adb:747:13]
  ; IF statement
  ; -- evaluate condition
  %t162 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t163 = getelementptr i8, ptr %t162, i64 20  ; field
  %t164 = load i8, ptr %t163  ; .Overflowed
  %t165 = icmp ne i8 %t164, 0
  br i1 %t165, label %L1056, label %L1057  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1056:
  ; [sparrow-postgres.adb:748:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t167 = getelementptr [32 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.168 = insertvalue {ptr, ptr} undef, ptr %t167, 0
  %fat.169 = insertvalue {ptr, ptr} %fat.data.168, ptr @.bnd53, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12539, {ptr, ptr} %fat.169)
  br label %L1055
L1057:
  br label %L1055
  ; -- END IF
L1055:
  ; [sparrow-postgres.adb:750:13]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t171 = getelementptr i8, ptr %this_s12539, i64 50  ; field
  %t173 = load {ptr, ptr}, ptr %t171
  store {ptr, ptr} %t173, ptr %t172  ; copy-in
  %t175 = getelementptr i8, ptr %this_s12539, i64 66  ; field
  %t177 = load i32, ptr %t175
  store i32 %t177, ptr %t176  ; copy-in
  %t179 = getelementptr i8, ptr %t178, i64 0  ; field
  %t180 = load i32, ptr %start_s12549, !range !10
  store i32 %t180, ptr %t179
  %t181 = getelementptr i8, ptr %t178, i64 4  ; field
  %t182 = add i32 0, 4
  %t185 = icmp sge i32 %t182, -1
  %t186 = icmp sle i32 %t182, 2147483647
  %t187 = and i1 %t185, %t186
  br i1 %t187, label %L1059, label %L1058, !prof !1
L1058:
  br label %L1019  ; bound check
L1059:
  store i32 %t182, ptr %t181
  %t190 = load i8, ptr %added_s12544
  store i8 %t190, ptr %t189  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t172, ptr %t176, ptr %t178, ptr %t189)
  %t191 = load {ptr, ptr}, ptr %t172  ; copy-out
  store {ptr, ptr} %t191, ptr %t171  ; OUT param copy-back
  %t192 = load i32, ptr %t176  ; copy-out
  %t195 = icmp sge i32 %t192, 0
  %t196 = icmp sle i32 %t192, 2147483647
  %t197 = and i1 %t195, %t196
  br i1 %t197, label %L1061, label %L1060, !prof !1
L1060:
  br label %L1019  ; bound check
L1061:
  store i32 %t192, ptr %t175  ; OUT param copy-back
  %t198 = load i8, ptr %t189  ; copy-out
  %t201 = sext i8 %t198 to i32
  %t202 = icmp sge i32 %t201, 0
  %t203 = icmp sle i32 %t201, 1
  %t204 = and i1 %t202, %t203
  br i1 %t204, label %L1063, label %L1062, !prof !1
L1062:
  br label %L1019  ; bound check
L1063:
  store i8 %t198, ptr %added_s12544  ; OUT param copy-back
  ; [sparrow-postgres.adb:751:13]
  ; IF statement
  ; -- evaluate condition
  %t205 = load i8, ptr %added_s12544
  %t207 = icmp ne i8 %t205, 0
  %t208 = xor i1 %t207, 1
  %t206 = zext i1 %t208 to i8
  %t209 = icmp ne i8 %t206, 0
  br i1 %t209, label %L1065, label %L1066  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1065:
  ; [sparrow-postgres.adb:752:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t211 = getelementptr [30 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.212 = insertvalue {ptr, ptr} undef, ptr %t211, 0
  %fat.213 = insertvalue {ptr, ptr} %fat.data.212, ptr @.bnd54, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12539, {ptr, ptr} %fat.213)
  br label %L1064
L1066:
  br label %L1064
  ; -- END IF
L1064:
  br label %L1049
L1049:
  %Column.at.last.214 = icmp eq i32 %t141, %t137
  br i1 %Column.at.last.214, label %L1050, label %L1067  ; -> loop.exit / loop.inc
L1067:
  %t215 = add nsw i32 %t141, 1
  store i32 %t215, ptr %column_s12548
  br label %L1048
L1050:
  ; [sparrow-postgres.adb:757:7]
  ; ASSIGN .First_Field :=
  %t217 = getelementptr i8, ptr %result_s12541, i64 6  ; field
  %t219 = getelementptr i8, ptr %this_s12539, i64 66  ; field
  %t220 = load i32, ptr %t219  ; .Field_Count
  %t221 = add i32 0, 1
  %t223 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t220, i32 %t221)
  %t224 = extractvalue {i32, i1} %t223, 0
  %t225 = extractvalue {i32, i1} %t223, 1
  br i1 %t225, label %L1068, label %L1069, !prof !0
L1068:
  br label %L1019  ; arithmetic overflow
L1069:
  %t228 = icmp sge i32 %t224, 1
  %t229 = icmp sle i32 %t224, 2147483647
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L1071, label %L1070, !prof !1
L1070:
  br label %L1019  ; bound check
L1071:
  store i32 %t224, ptr %t217  ; assignment
  ; [sparrow-postgres.adb:758:7]
  ; ASSIGN .Column_Count :=
  %t232 = getelementptr i8, ptr %result_s12541, i64 14  ; field
  ; apply NATURAL (type conversion)
  %t233 = load i32, ptr %columns_s12543
  %t236 = icmp sge i32 %t233, 0
  %t237 = icmp sle i32 %t233, 2147483647
  %t238 = and i1 %t236, %t237
  br i1 %t238, label %L1073, label %L1072, !prof !1
L1072:
  br label %L1019  ; bound check
L1073:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t233, ptr %t232  ; assignment
  ; [sparrow-postgres.adb:759:7]
  ; FOR Row IN  ... LOOP
  ; -- storage for loop parameter Row
  ; -- compute range bounds
  %t239 = add i32 0, 0
  %t240 = load i32, ptr %rows_s12542
  %t241 = add i32 0, 1
  %t243 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t240, i32 %t241)
  %t244 = extractvalue {i32, i1} %t243, 0
  %t245 = extractvalue {i32, i1} %t243, 1
  br i1 %t245, label %L1074, label %L1075, !prof !0
L1074:
  br label %L1019  ; arithmetic overflow
L1075:
  ; -- loop.entry: no iteration at all if the range is null
  %Row.range.null = icmp sgt i32 %t239, %t244
  br i1 %Row.range.null, label %L1079, label %L1076, !prof !5  ; -> loop.exit / loop.init
L1076:
  store i32 %t239, ptr %row_s12550
  %iteration.mark.247 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1077
L1077:
  %t248 = load i32, ptr %row_s12550
  %ss.mark.entry.250 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.250, ptr %ss.mark.249
  ; [sparrow-postgres.adb:760:10]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t251 = add i32 0, 0
  %t252 = load i32, ptr %columns_s12543
  %t253 = add i32 0, 1
  %t255 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t252, i32 %t253)
  %t256 = extractvalue {i32, i1} %t255, 0
  %t257 = extractvalue {i32, i1} %t255, 1
  br i1 %t257, label %L1080, label %L1081, !prof !0
L1080:
  br label %L1019  ; arithmetic overflow
L1081:
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null.258 = icmp sgt i32 %t251, %t256
  br i1 %Column.range.null.258, label %L1085, label %L1082, !prof !5  ; -> loop.exit / loop.init
L1082:
  store i32 %t251, ptr %column_s12551
  %iteration.mark.259 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1083
L1083:
  %t260 = load i32, ptr %column_s12551
  %ss.mark.entry.262 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.262, ptr %ss.mark.261
  ; [sparrow-postgres.adb:761:13]
  ; IF statement
  ; -- evaluate condition
  ; apply PQgetisnull (function)
  %t263 = load i64, ptr %source_s12540
  %t264 = load i32, ptr %row_s12550
  %t265 = load i32, ptr %column_s12551
  %t266 = call i32 @sparrow__postgres__pqgetisnull_s3011166630(i64 %t263, i32 %t264, i32 %t265)
  %t267 = add i32 0, 1
  %t268 = icmp eq i32 %t266, %t267
  %t269 = zext i1 %t268 to i8
  %t270 = icmp ne i8 %t269, 0
  br i1 %t270, label %L1087, label %L1088  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1087:
  ; [sparrow-postgres.adb:762:16]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t272 = getelementptr i8, ptr %this_s12539, i64 50  ; field
  %t274 = load {ptr, ptr}, ptr %t272
  store {ptr, ptr} %t274, ptr %t273  ; copy-in
  %t276 = getelementptr i8, ptr %this_s12539, i64 66  ; field
  %t278 = load i32, ptr %t276
  store i32 %t278, ptr %t277  ; copy-in
  ; apply Field (type conversion)
  %t282 = load i8, ptr %added_s12544
  store i8 %t282, ptr %t281  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t273, ptr %t277, ptr @sparrow__postgres_wire__null_field, ptr %t281)
  %t283 = load {ptr, ptr}, ptr %t273  ; copy-out
  store {ptr, ptr} %t283, ptr %t272  ; OUT param copy-back
  %t284 = load i32, ptr %t277  ; copy-out
  %t287 = icmp sge i32 %t284, 0
  %t288 = icmp sle i32 %t284, 2147483647
  %t289 = and i1 %t287, %t288
  br i1 %t289, label %L1090, label %L1089, !prof !1
L1089:
  br label %L1019  ; bound check
L1090:
  store i32 %t284, ptr %t276  ; OUT param copy-back
  %t290 = load i8, ptr %t281  ; copy-out
  %t293 = sext i8 %t290 to i32
  %t294 = icmp sge i32 %t293, 0
  %t295 = icmp sle i32 %t293, 1
  %t296 = and i1 %t294, %t295
  br i1 %t296, label %L1092, label %L1091, !prof !1
L1091:
  br label %L1019  ; bound check
L1092:
  store i8 %t290, ptr %added_s12544  ; OUT param copy-back
  br label %L1086
L1088:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:764:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.298 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.298, ptr %ss.mark.297
  ; [sparrow-postgres.adb:765:19]
  ; CONST Length : i32
  ; apply NATURAL (type conversion)
  ; apply PQgetlength (function)
  %t299 = load i64, ptr %source_s12540
  %t300 = load i32, ptr %row_s12550
  %t301 = load i32, ptr %column_s12551
  %t302 = call i32 @sparrow__postgres__pqgetlength_s3011166630(i64 %t299, i32 %t300, i32 %t301)
  %t305 = icmp sge i32 %t302, 0
  %t306 = icmp sle i32 %t302, 2147483647
  %t307 = and i1 %t305, %t306
  br i1 %t307, label %L1094, label %L1093, !prof !1
L1093:
  br label %L1019  ; bound check
L1094:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t302, ptr %length_s12552
  ; [sparrow-postgres.adb:766:19]
  ; CONST Bytes : {ptr, ptr}
  ; apply From_C (function)
  ; apply PQgetvalue (function)
  %t308 = load i64, ptr %source_s12540
  %t309 = load i32, ptr %row_s12550
  %t310 = load i32, ptr %column_s12551
  %t311 = call i64 @sparrow__postgres__pqgetvalue_s3837083093(i64 %t308, i32 %t309, i32 %t310)
  %t312 = load i32, ptr %length_s12552, !range !7
  %t313 = call {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64 %t311, i32 %t312)
  store {ptr, ptr} %t313, ptr %bytes_s12553  ; the object IS the result
  ; [sparrow-postgres.adb:767:19]
  ; CONST Start : i32
  %t315 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t316 = getelementptr i8, ptr %t315, i64 16  ; field
  %t317 = load i32, ptr %t316  ; .Length
  %t318 = add i32 0, 1
  %t320 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t317, i32 %t318)
  %t321 = extractvalue {i32, i1} %t320, 0
  %t322 = extractvalue {i32, i1} %t320, 1
  br i1 %t322, label %L1095, label %L1096, !prof !0
L1095:
  br label %L1019  ; arithmetic overflow
L1096:
  %t325 = icmp sge i32 %t321, 1
  %t326 = icmp sle i32 %t321, 2147483647
  %t327 = and i1 %t325, %t326
  br i1 %t327, label %L1098, label %L1097, !prof !1
L1097:
  br label %L1019  ; bound check
L1098:
  store i32 %t321, ptr %start_s12554
  ; [sparrow-postgres.adb:769:19]
  ; CALL Append
  ; apply Append (procedure)
  %t329 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t330 = load {ptr, ptr}, ptr %bytes_s12553
  call void @sparrow__buffers__append_s3228682939(ptr %t329, {ptr, ptr} %t330)
  ; [sparrow-postgres.adb:770:19]
  ; IF statement
  ; -- evaluate condition
  %t332 = getelementptr i8, ptr %this_s12539, i64 29  ; field
  %t333 = getelementptr i8, ptr %t332, i64 20  ; field
  %t334 = load i8, ptr %t333  ; .Overflowed
  %t335 = icmp ne i8 %t334, 0
  br i1 %t335, label %L1100, label %L1101  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1100:
  ; [sparrow-postgres.adb:771:22]
  ; CALL Fail
  ; apply Fail (procedure)
  %t337 = getelementptr [32 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.338 = insertvalue {ptr, ptr} undef, ptr %t337, 0
  %fat.339 = insertvalue {ptr, ptr} %fat.data.338, ptr @.bnd55, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12539, {ptr, ptr} %fat.339)
  br label %L1099
L1101:
  br label %L1099
  ; -- END IF
L1099:
  ; [sparrow-postgres.adb:773:19]
  ; CALL Add_Field
  ; apply Add_Field (procedure)
  %t341 = getelementptr i8, ptr %this_s12539, i64 50  ; field
  %t343 = load {ptr, ptr}, ptr %t341
  store {ptr, ptr} %t343, ptr %t342  ; copy-in
  %t345 = getelementptr i8, ptr %this_s12539, i64 66  ; field
  %t347 = load i32, ptr %t345
  store i32 %t347, ptr %t346  ; copy-in
  %t349 = getelementptr i8, ptr %t348, i64 0  ; field
  %t350 = load i32, ptr %start_s12554, !range !10
  store i32 %t350, ptr %t349
  %t351 = getelementptr i8, ptr %t348, i64 4  ; field
  %t352 = load i32, ptr %length_s12552, !range !7
  store i32 %t352, ptr %t351
  %t355 = load i8, ptr %added_s12544
  store i8 %t355, ptr %t354  ; copy-in
  call void @sparrow__postgres__add_field_s2909021430(ptr %t342, ptr %t346, ptr %t348, ptr %t354)
  %t356 = load {ptr, ptr}, ptr %t342  ; copy-out
  store {ptr, ptr} %t356, ptr %t341  ; OUT param copy-back
  %t357 = load i32, ptr %t346  ; copy-out
  %t360 = icmp sge i32 %t357, 0
  %t361 = icmp sle i32 %t357, 2147483647
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L1103, label %L1102, !prof !1
L1102:
  br label %L1019  ; bound check
L1103:
  store i32 %t357, ptr %t345  ; OUT param copy-back
  %t363 = load i8, ptr %t354  ; copy-out
  %t366 = sext i8 %t363 to i32
  %t367 = icmp sge i32 %t366, 0
  %t368 = icmp sle i32 %t366, 1
  %t369 = and i1 %t367, %t368
  br i1 %t369, label %L1105, label %L1104, !prof !1
L1104:
  br label %L1019  ; bound check
L1105:
  store i8 %t363, ptr %added_s12544  ; OUT param copy-back
  %ss.mark.held.370 = load { ptr, i64, i64 }, ptr %ss.mark.297
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.370)  ; secondary stack master left
  br label %L1086
  ; -- END IF
L1086:
  ; [sparrow-postgres.adb:776:13]
  ; IF statement
  ; -- evaluate condition
  %t371 = load i8, ptr %added_s12544
  %t373 = icmp ne i8 %t371, 0
  %t374 = xor i1 %t373, 1
  %t372 = zext i1 %t374 to i8
  %t375 = icmp ne i8 %t372, 0
  br i1 %t375, label %L1107, label %L1108  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1107:
  ; [sparrow-postgres.adb:777:16]
  ; CALL Fail
  ; apply Fail (procedure)
  %t377 = getelementptr [30 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.378 = insertvalue {ptr, ptr} undef, ptr %t377, 0
  %fat.379 = insertvalue {ptr, ptr} %fat.data.378, ptr @.bnd56, 1
  call void @sparrow__postgres__fail_s2398935535(ptr %this_s12539, {ptr, ptr} %fat.379)
  br label %L1106
L1108:
  br label %L1106
  ; -- END IF
L1106:
  %ss.mark.held.380 = load { ptr, i64, i64 }, ptr %ss.mark.261
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.380)  ; secondary stack master left
  br label %L1084
L1084:
  %Column.at.last.381 = icmp eq i32 %t260, %t256
  br i1 %Column.at.last.381, label %L1085, label %L1109  ; -> loop.exit / loop.inc
L1109:
  %t382 = add nsw i32 %t260, 1
  store i32 %t382, ptr %column_s12551
  br label %L1083
L1085:
  ; [sparrow-postgres.adb:780:10]
  ; ASSIGN .Row_Count :=
  %t384 = getelementptr i8, ptr %result_s12541, i64 10  ; field
  %t386 = getelementptr i8, ptr %result_s12541, i64 10  ; field
  %t387 = load i32, ptr %t386  ; .Row_Count
  %t388 = add i32 0, 1
  %t390 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t387, i32 %t388)
  %t391 = extractvalue {i32, i1} %t390, 0
  %t392 = extractvalue {i32, i1} %t390, 1
  br i1 %t392, label %L1110, label %L1111, !prof !0
L1110:
  br label %L1019  ; arithmetic overflow
L1111:
  %t395 = icmp sge i32 %t391, 0
  %t396 = icmp sle i32 %t391, 2147483647
  %t397 = and i1 %t395, %t396
  br i1 %t397, label %L1113, label %L1112, !prof !1
L1112:
  br label %L1019  ; bound check
L1113:
  store i32 %t391, ptr %t384  ; assignment
  %ss.mark.held.398 = load { ptr, i64, i64 }, ptr %ss.mark.249
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.398)  ; secondary stack master left
  br label %L1078
L1078:
  %Row.at.last = icmp eq i32 %t248, %t244
  br i1 %Row.at.last, label %L1079, label %L1114  ; -> loop.exit / loop.inc
L1114:
  %t400 = add nsw i32 %t248, 1
  store i32 %t400, ptr %row_s12550
  br label %L1077
L1079:
  %ss.mark.held.401 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.401)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Read_Results
  ; [sparrow-postgres.adb:784:4]
; ============================================================
define void @sparrow__postgres__read_results_s2329365893(ptr nonnull noalias dereferenceable(643) %p0, ptr nonnull noalias nocapture %p1, i8 %p2) {
entry:
  %keep_earlier_s12557 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %done_s12558 = alloca i32
  %seen_s12559 = alloca i8, align 4
  %answer_s12560 = alloca i64
  %t27 = alloca i32
  %t37 = alloca i64  ; element index
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %result__renamed_addr_s12561 = alloca ptr  ; renamed address slot
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1116, label %L1115, !prof !1  ; stack extent probe
L1115:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1116
L1116:
  %this_s12555 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %results_s12556 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %keep_earlier_s12557
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:785:7]
  ; VAR Done : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %done_s12558
  ; [sparrow-postgres.adb:786:7]
  ; VAR Seen : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %seen_s12559
  ; [sparrow-postgres.adb:787:7]
  ; VAR Answer : i64
  ; [sparrow-postgres.adb:789:7]
  ; ASSIGN Results :=
  %t9 = load {ptr, ptr}, ptr %results_s12556
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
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
  %t21 = mul i64 %t20, 27
  %t22 = icmp slt i64 %t21, 0
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L1117, label %L1118, !prof !0
L1117:
  br label %L1119
L1119:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; aggregate size exceeds INTEGER range
  unreachable
L1118:
  %t26 = call ptr @__ada_sec_stack_alloc(i64 %t23)  ; an actual too large to trust to the stack
  %t28 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t28, label %L1123, label %L1120, !prof !5  ; -> loop.exit / loop.init
L1120:
  store i32 %a1.first, ptr %t27
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1121
L1121:
  %t30 = load i32, ptr %t27
  %t31 = sub i32 %t30, %a1.first
  %t32 = sext i32 %t31 to i64
  %t33 = mul i64 %t32, 27
  %t34 = getelementptr i8, ptr %t26, i64 %t33
  call void @llvm.memset.p0.i64(ptr %t34, i8 0, i64 27, i1 false)  ; array defaults
  %t39 = icmp uge i64 0, 1
  br i1 %t39, label %L1127, label %L1124, !prof !5  ; -> loop.exit / loop.init
L1124:
  store i64 0, ptr %t37
  %iteration.mark.40 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1125
L1125:
  %t41 = load i64, ptr %t37
  %t42 = mul i64 %t41, 27
  %t43 = getelementptr i8, ptr %t34, i64 %t42
  %t45 = getelementptr i8, ptr %t43, i64 0  ; Succeeded default
  store i8 0, ptr %t45
  %t49 = sext i32 1 to i64
  %t50 = sext i32 5 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t57 = sext i32 1 to i64
  %t58 = sext i32 5 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = sext i32 1 to i64
  %t64 = sext i32 5 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = sext i32 1 to i64
  %t70 = sext i32 5 to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = icmp ne i64 %t68, 0
  %t76 = icmp ne i64 %t54, 0
  %t77 = or i1 %t75, %t76
  %t78 = icmp ne i64 %t62, %t74
  %t79 = and i1 %t78, %t77
  br i1 %t79, label %L1128, label %L1129, !prof !0
L1128:
  br label %L1130
L1130:
  %t80 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t80)  ; length check failed
  unreachable
L1129:
  %t83 = icmp ne i32 1, 1
  br i1 %t83, label %L1131, label %L1132, !prof !0
L1131:
  br label %L1130  ; record component array default does not slide
L1132:
  %t84 = getelementptr i8, ptr %t43, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t84, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t85 = add i32 0, 1
  %t88 = icmp sge i32 %t85, 1
  %t89 = icmp sle i32 %t85, 2147483647
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L1134, label %L1133, !prof !1
L1133:
  br label %L1130  ; bound check
L1134:
  %t91 = getelementptr i8, ptr %t43, i64 6  ; First_Field default
  store i32 %t85, ptr %t91
  %t92 = add i32 0, 0
  %t95 = icmp sge i32 %t92, 0
  %t96 = icmp sle i32 %t92, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L1136, label %L1135, !prof !1
L1135:
  br label %L1130  ; bound check
L1136:
  %t98 = getelementptr i8, ptr %t43, i64 10  ; Row_Count default
  store i32 %t92, ptr %t98
  %t99 = add i32 0, 0
  %t102 = icmp sge i32 %t99, 0
  %t103 = icmp sle i32 %t99, 2147483647
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L1138, label %L1137, !prof !1
L1137:
  br label %L1130  ; bound check
L1138:
  %t105 = getelementptr i8, ptr %t43, i64 14  ; Column_Count default
  store i32 %t99, ptr %t105
  %t106 = add i32 0, 0
  %t109 = icmp sge i32 %t106, 0
  %t110 = icmp sle i32 %t106, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L1140, label %L1139, !prof !1
L1139:
  br label %L1130  ; bound check
L1140:
  %t112 = getelementptr i8, ptr %t43, i64 18  ; Affected_Rows default
  store i32 %t106, ptr %t112
  %t113 = add i32 0, 0
  %t116 = icmp sge i32 %t113, 0
  %t117 = icmp sle i32 %t113, 2147483647
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L1142, label %L1141, !prof !1
L1141:
  br label %L1130  ; bound check
L1142:
  %t119 = getelementptr i8, ptr %t43, i64 22  ; First_Name default
  store i32 %t113, ptr %t119
  %t121 = getelementptr i8, ptr %t43, i64 26  ; As_Text default
  store i8 0, ptr %t121
  br label %L1126
L1126:
  %t124 = add nuw i64 %t41, 1
  store i64 %t124, ptr %t37
  %t125 = icmp ult i64 %t124, 1
  br i1 %t125, label %L1125, label %L1127
L1127:
  br label %L1122
L1122:
  %t126 = icmp eq i32 %t30, %a1.last
  br i1 %t126, label %L1123, label %L1143  ; -> loop.exit / loop.inc
L1143:
  %t127 = add nsw i32 %t30, 1
  store i32 %t127, ptr %t27
  br label %L1121
L1123:
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.129
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.130
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds.134 = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t139 = sext i32 %a1.first.136 to i64
  %t140 = sext i32 %a1.last.138 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %t145 = icmp slt i64 %t144, 0
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = mul i64 %t146, 27  ; * element size
  %a.bounds.148 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t153 = sext i32 %a1.first.150 to i64
  %t154 = sext i32 %a1.last.152 to i64
  %t155 = sub i64 %t154, %t153
  %t156 = add i64 %t155, 1
  %t157 = icmp sgt i64 %t153, %t154
  %t158 = select i1 %t157, i64 0, i64 %t156
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %t163 = sext i32 %a1.first.160 to i64
  %t164 = sext i32 %a1.last.162 to i64
  %t165 = sub i64 %t164, %t163
  %t166 = add i64 %t165, 1
  %t167 = icmp sgt i64 %t163, %t164
  %t168 = select i1 %t167, i64 0, i64 %t166
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %t173 = sext i32 %a1.first.170 to i64
  %t174 = sext i32 %a1.last.172 to i64
  %t175 = sub i64 %t174, %t173
  %t176 = add i64 %t175, 1
  %t177 = icmp sgt i64 %t173, %t174
  %t178 = select i1 %t177, i64 0, i64 %t176
  %a1.first.addr.179 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.180 = load i32, ptr %a1.first.addr.179
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %t183 = sext i32 %a1.first.180 to i64
  %t184 = sext i32 %a1.last.182 to i64
  %t185 = sub i64 %t184, %t183
  %t186 = add i64 %t185, 1
  %t187 = icmp sgt i64 %t183, %t184
  %t188 = select i1 %t187, i64 0, i64 %t186
  %t189 = icmp ne i64 %t168, 0
  %t190 = icmp ne i64 %t188, 0
  %t191 = or i1 %t189, %t190
  %t192 = icmp ne i64 %t158, %t178
  %t193 = and i1 %t192, %t191
  br i1 %t193, label %L1144, label %L1145, !prof !0
L1144:
  br label %L1130  ; length check failed
L1145:
  %a.data.194 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.194, i64 %t147, i1 false)
  ; [sparrow-postgres.adb:790:7]
  ; CALL Require_Connection
  ; apply Require_Connection (procedure)
  call void @sparrow__postgres__require_connection_s2757904373(ptr %this_s12555)
  ; [sparrow-postgres.adb:791:7]
  ; IF statement
  ; -- evaluate condition
  %t196 = load i8, ptr %keep_earlier_s12557, !range !8
  %t198 = icmp ne i8 %t196, 0
  %t199 = xor i1 %t198, 1
  %t197 = zext i1 %t199 to i8
  %t200 = icmp ne i8 %t197, 0
  br i1 %t200, label %L1147, label %L1148  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1147:
  ; [sparrow-postgres.adb:792:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t202 = getelementptr i8, ptr %this_s12555, i64 29  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t202)
  ; [sparrow-postgres.adb:793:10]
  ; ASSIGN .Field_Count :=
  %t204 = getelementptr i8, ptr %this_s12555, i64 66  ; field
  %t205 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t205, ptr %t204  ; assignment
  br label %L1146
L1148:
  br label %L1146
  ; -- END IF
L1146:
  ; [sparrow-postgres.adb:796:7]
  ; LOOP (anonymous)
  %iteration.mark.206 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1149
  ; -- loop header (L1149)
L1149:
  br label %L1150
  ; -- loop body (L1150)
L1150:
  ; [sparrow-postgres.adb:797:10]
  ; ASSIGN Answer :=
  ; apply PQgetResult (function)
  %t208 = getelementptr i8, ptr %this_s12555, i64 0  ; field
  %t209 = load i64, ptr %t208  ; .Handle
  %t210 = call i64 @sparrow__postgres__pqgetresult_s2657558939(i64 %t209)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t210, ptr %answer_s12560  ; assignment
  ; [sparrow-postgres.adb:798:10]
  ; IF statement
  ; -- evaluate condition
  %t212 = load i64, ptr %answer_s12560
  %t214 = icmp eq i64 %t212, 0
  %t215 = zext i1 %t214 to i8
  %t216 = icmp ne i8 %t215, 0
  br i1 %t216, label %L1153, label %L1154  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1153:
  ; [sparrow-postgres.adb:800:13]
  ; IF statement
  ; -- evaluate condition
  %t217 = load i8, ptr %seen_s12559, !range !8
  %t219 = icmp ne i8 %t217, 0
  %t220 = xor i1 %t219, 1
  %t218 = zext i1 %t220 to i8
  %t221 = icmp ne i8 %t218, 0
  br i1 %t221, label %L1156, label %L1157  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1156:
  ; [sparrow-postgres.adb:801:16]
  ; CALL Fail_From_Library
  ; apply Fail_From_Library (procedure)
  %t223 = getelementptr [55 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.224 = insertvalue {ptr, ptr} undef, ptr %t223, 0
  %fat.225 = insertvalue {ptr, ptr} %fat.data.224, ptr @.bnd57, 1
  call void @sparrow__postgres__fail_from_library_s2398935535(ptr %this_s12555, {ptr, ptr} %fat.225)
  br label %L1155
L1157:
  br label %L1155
  ; -- END IF
L1155:
  ; [sparrow-postgres.adb:803:13]
  ; ASSIGN Seen :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %seen_s12559  ; assignment
  ; [sparrow-postgres.adb:804:13]
  ; ASSIGN Done :=
  %t228 = load i32, ptr %done_s12558, !range !7
  %t229 = add i32 0, 1
  %t231 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t228, i32 %t229)
  %t232 = extractvalue {i32, i1} %t231, 0
  %t233 = extractvalue {i32, i1} %t231, 1
  br i1 %t233, label %L1158, label %L1159, !prof !0
L1158:
  br label %L1130  ; arithmetic overflow
L1159:
  %t237 = icmp sge i32 %t232, 0
  %t238 = icmp sle i32 %t232, 2147483647
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L1161, label %L1160, !prof !1
L1160:
  br label %L1130  ; bound check
L1161:
  store i32 %t232, ptr %done_s12558  ; assignment
  br label %L1152

  ; -- ELSIF #1
  ; [sparrow-postgres.adb:805:10]
L1154:
  ; apply PQresultStatus (function)
  %t240 = load i64, ptr %answer_s12560
  %t241 = call i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %t240)
  %t243 = icmp eq i32 %t241, 10
  %t244 = zext i1 %t243 to i8
  %t245 = icmp ne i8 %t244, 0
  br i1 %t245, label %L1162, label %L1163  ; ELSIF cond
L1162:
  ; [sparrow-postgres.adb:806:13]
  ; CALL PQclear
  ; apply PQclear (procedure)
  %t246 = load i64, ptr %answer_s12560
  call void @sparrow__postgres__pqclear_s3976579171(i64 %t246)
  ; [sparrow-postgres.adb:807:13]
  ; EXIT (innermost loop)
  br label %L1151  ; unconditional exit
L1163:
  ; -- ELSE branch
  ; [sparrow-postgres.adb:809:13]
  ; ASSIGN Seen :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %seen_s12559  ; assignment
  ; [sparrow-postgres.adb:810:13]
  ; IF statement
  ; -- evaluate condition
  %t249 = load i32, ptr %done_s12558, !range !7
  %t251 = load {ptr, ptr}, ptr %results_s12556
  %a.bounds.252 = extractvalue {ptr, ptr} %t251, 1
  %a1.first.addr.253 = getelementptr inbounds i32, ptr %a.bounds.252, i32 0
  %a1.first.254 = load i32, ptr %a1.first.addr.253
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.252, i32 1
  %a1.last.256 = load i32, ptr %a1.last.addr.255
  %t257 = sext i32 %a1.first.254 to i64
  %t258 = sext i32 %a1.last.256 to i64
  %t259 = sub i64 %t258, %t257
  %t260 = add i64 %t259, 1
  %t261 = icmp sgt i64 %t257, %t258
  %t262 = select i1 %t261, i64 0, i64 %t260
  %t264 = sext i32 %t249 to i64
  %t263 = icmp slt i64 %t264, %t262
  %t265 = zext i1 %t263 to i8
  %t266 = icmp ne i8 %t265, 0
  br i1 %t266, label %L1165, label %L1166  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1165:
  ; [sparrow-postgres.adb:811:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t267 = load {ptr, ptr}, ptr %results_s12556
  %a.data.268 = extractvalue {ptr, ptr} %t267, 0
  %a.bounds.269 = extractvalue {ptr, ptr} %t267, 1
  %a1.first.addr.270 = getelementptr inbounds i32, ptr %a.bounds.269, i32 0
  %a1.first.271 = load i32, ptr %a1.first.addr.270
  %a1.last.addr.272 = getelementptr inbounds i32, ptr %a.bounds.269, i32 1
  %a1.last.273 = load i32, ptr %a1.last.addr.272
  %t275 = load {ptr, ptr}, ptr %results_s12556
  %a.bounds.276 = extractvalue {ptr, ptr} %t275, 1
  %a1.first.addr.277 = getelementptr inbounds i32, ptr %a.bounds.276, i32 0
  %a1.first.278 = load i32, ptr %a1.first.addr.277
  %t279 = load i32, ptr %done_s12558, !range !7
  %t281 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L1167, label %L1168, !prof !0
L1167:
  br label %L1130  ; arithmetic overflow
L1168:
  %a.last = sext i32 %t282 to i64
  %t285 = sext i32 %a1.first.271 to i64
  %t286 = sext i32 %a1.last.273 to i64
  %index.offset = sub i64 %a.last, %t285  ; index - first
  %t288 = sub i64 %t286, %t285
  %t289 = add i64 %t288, 1
  %t290 = icmp slt i64 %t289, 1
  %index.room = select i1 %t290, i64 0, i64 %t289  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1169, label %L1170, !prof !0
L1169:
  br label %L1130  ; index check failed
L1170:
  %t293 = sext i32 %t282 to i64
  %t294 = sext i32 %a1.first.271 to i64
  %elt.offset = sub nsw i64 %t293, %t294  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [27 x i8], ptr %a.data.268, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %result__renamed_addr_s12561
  ; [sparrow-postgres.adb:814:19]
  ; CALL Describe
  ; apply Describe (procedure)
  %t298 = load i64, ptr %answer_s12560
  %t299 = load ptr, ptr %result__renamed_addr_s12561  ; renamed address
  call void @sparrow__postgres__describe_s2252769884(ptr %this_s12555, i64 %t298, ptr %t299)
  ; [sparrow-postgres.adb:815:19]
  ; IF statement
  ; -- evaluate condition
  ; apply PQresultStatus (function)
  %t300 = load i64, ptr %answer_s12560
  %t301 = call i32 @sparrow__postgres__pqresultstatus_s2296585664(i64 %t300)
  %t303 = icmp eq i32 %t301, 2
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L1172, label %L1173  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1172:
  ; [sparrow-postgres.adb:816:22]
  ; CALL Take_Rows
  ; apply Take_Rows (procedure)
  %t307 = load i64, ptr %answer_s12560
  %t308 = load ptr, ptr %result__renamed_addr_s12561  ; renamed address
  call void @sparrow__postgres__take_rows_s2252769884(ptr %this_s12555, i64 %t307, ptr %t308)
  br label %L1171
L1173:
  br label %L1171
  ; -- END IF
L1171:
  br label %L1164
L1166:
  br label %L1164
  ; -- END IF
L1164:
  ; [sparrow-postgres.adb:820:13]
  ; CALL PQclear
  ; apply PQclear (procedure)
  %t309 = load i64, ptr %answer_s12560
  call void @sparrow__postgres__pqclear_s3976579171(i64 %t309)
  br label %L1152
  ; -- END IF
L1152:
  ; -- back to loop header
  br label %L1149
  ; -- END LOOP (L1151)
L1151:
  ; [sparrow-postgres.adb:826:7]
  ; IF statement
  ; -- evaluate condition
  ; apply PQexitPipelineMode (function)
  %t311 = getelementptr i8, ptr %this_s12555, i64 0  ; field
  %t312 = load i64, ptr %t311  ; .Handle
  %t313 = call i32 @sparrow__postgres__pqexitpipelinemode_s2296585664(i64 %t312)
  %t314 = add i32 0, 1
  %t315 = icmp ne i32 %t313, %t314
  %t316 = zext i1 %t315 to i8
  %t317 = icmp ne i8 %t316, 0
  br i1 %t317, label %L1175, label %L1176  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1175:
  br label %L1174
L1176:
  br label %L1174
  ; -- END IF
L1174:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Fetch
  ; [sparrow-postgres.adb:831:4]
; ============================================================
define void @sparrow__postgres__fetch_s3370847276(ptr nonnull noalias dereferenceable(643) %p0, ptr nonnull noalias nocapture dereferenceable(27) %p1) {
entry:
  %results_s12565 = alloca [1 x [27 x i8]], align 4
  %t7 = alloca i64  ; element index
  %t102 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1178, label %L1177, !prof !1  ; stack extent probe
L1177:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1178
L1178:
  %this_s12563 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12564 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:832:7]
  ; VAR Results : ptr
  %t5 = getelementptr i8, ptr %results_s12565, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 27, i1 false)  ; defaults
  %t9 = icmp uge i64 0, 1
  br i1 %t9, label %L1182, label %L1179, !prof !5  ; -> loop.exit / loop.init
L1179:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1180
L1180:
  %t11 = load i64, ptr %t7
  %t12 = mul i64 %t11, 27
  %t13 = getelementptr i8, ptr %t5, i64 %t12
  %t15 = getelementptr i8, ptr %t13, i64 0  ; Succeeded default
  store i8 0, ptr %t15
  %t19 = sext i32 1 to i64
  %t20 = sext i32 5 to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t27 = sext i32 1 to i64
  %t28 = sext i32 5 to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = sext i32 1 to i64
  %t34 = sext i32 5 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %t39 = sext i32 1 to i64
  %t40 = sext i32 5 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = icmp ne i64 %t38, 0
  %t46 = icmp ne i64 %t24, 0
  %t47 = or i1 %t45, %t46
  %t48 = icmp ne i64 %t32, %t44
  %t49 = and i1 %t48, %t47
  br i1 %t49, label %L1183, label %L1184, !prof !0
L1183:
  br label %L1185
L1185:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t50)  ; length check failed
  unreachable
L1184:
  %t53 = icmp ne i32 1, 1
  br i1 %t53, label %L1186, label %L1187, !prof !0
L1186:
  br label %L1185  ; record component array default does not slide
L1187:
  %t54 = getelementptr i8, ptr %t13, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t54, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t55 = add i32 0, 1
  %t58 = icmp sge i32 %t55, 1
  %t59 = icmp sle i32 %t55, 2147483647
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L1189, label %L1188, !prof !1
L1188:
  br label %L1185  ; bound check
L1189:
  %t61 = getelementptr i8, ptr %t13, i64 6  ; First_Field default
  store i32 %t55, ptr %t61
  %t62 = add i32 0, 0
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L1191, label %L1190, !prof !1
L1190:
  br label %L1185  ; bound check
L1191:
  %t68 = getelementptr i8, ptr %t13, i64 10  ; Row_Count default
  store i32 %t62, ptr %t68
  %t69 = add i32 0, 0
  %t72 = icmp sge i32 %t69, 0
  %t73 = icmp sle i32 %t69, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L1193, label %L1192, !prof !1
L1192:
  br label %L1185  ; bound check
L1193:
  %t75 = getelementptr i8, ptr %t13, i64 14  ; Column_Count default
  store i32 %t69, ptr %t75
  %t76 = add i32 0, 0
  %t79 = icmp sge i32 %t76, 0
  %t80 = icmp sle i32 %t76, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L1195, label %L1194, !prof !1
L1194:
  br label %L1185  ; bound check
L1195:
  %t82 = getelementptr i8, ptr %t13, i64 18  ; Affected_Rows default
  store i32 %t76, ptr %t82
  %t83 = add i32 0, 0
  %t86 = icmp sge i32 %t83, 0
  %t87 = icmp sle i32 %t83, 2147483647
  %t88 = and i1 %t86, %t87
  br i1 %t88, label %L1197, label %L1196, !prof !1
L1196:
  br label %L1185  ; bound check
L1197:
  %t89 = getelementptr i8, ptr %t13, i64 22  ; First_Name default
  store i32 %t83, ptr %t89
  %t91 = getelementptr i8, ptr %t13, i64 26  ; As_Text default
  store i8 0, ptr %t91
  br label %L1181
L1181:
  %t94 = add nuw i64 %t11, 1
  store i64 %t94, ptr %t7
  %t95 = icmp ult i64 %t94, 1
  br i1 %t95, label %L1180, label %L1182
L1182:
  ; [sparrow-postgres.adb:834:7]
  ; CALL Sync
  ; apply Sync (procedure)
  call void @sparrow__postgres__sync_s2757904373(ptr %this_s12563)
  ; [sparrow-postgres.adb:835:7]
  ; CALL Flush
  ; apply Flush (procedure)
  call void @sparrow__postgres__flush_s2757904373(ptr %this_s12563)
  ; [sparrow-postgres.adb:836:7]
  ; CALL Read_Results
  ; apply Read_Results (procedure)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %results_s12565, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd58, 1
  store {ptr, ptr} %fat, ptr %t102
  call void @sparrow__postgres__read_results_s2329365893(ptr %this_s12563, ptr %t102, i8 0)
  ; [sparrow-postgres.adb:837:7]
  ; ASSIGN Result :=
  ; apply Results (symbol)
  %t106 = add i32 0, 1
  %t107 = zext i32 %t106 to i64
  %elt.offset = sub nsw i64 %t107, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [27 x i8], ptr %results_s12565, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12564, ptr %a.elt.addr, i64 27, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Try_Flush
  ; [sparrow-postgres.adb:840:4]
; ============================================================
define void @sparrow__postgres__try_flush_s2420718606(ptr nonnull noalias dereferenceable(643) %p0, ptr nonnull noalias nocapture dereferenceable(1) %p1) personality ptr @__ada_personality {
entry:
  %t6 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1199, label %L1198, !prof !1  ; stack extent probe
L1198:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1199
L1199:
  %this_s12566 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %sent_s12567 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; -- setup exception handler for statement part
  %t5 = call ptr @__ada_master_current()
  store ptr %t5, ptr %t6
  br label %L1201
L1203:
  %t7 = load ptr, ptr %t6
  call void @__ada_master_unwind(ptr %t7)
  br label %L1202
L1201:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-postgres.adb:841:7]
  ; CALL Flush
  ; apply Flush (procedure)
  invoke void @sparrow__postgres__flush_s2757904373(ptr %this_s12566)
          to label %L1205 unwind label %L1204
L1205:
  ; [sparrow-postgres.adb:842:7]
  ; ASSIGN Sent :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %sent_s12567  ; assignment
  ; -- normal exit: leave the protected frame
  br label %L1200
L1204:
  %t11 = landingpad { ptr, i32 }
          cleanup
  br label %L1203
L1202:
  ; -- EXCEPTION handler entry (L1202)
  %t12 = call i64 @__ada_current_exception()
  %t13 = ptrtoint ptr @__exc.sparrow__postgres__connection_error to i64
  %t14 = icmp eq i64 %t12, %t13
  br i1 %t14, label %L1207, label %L1206
L1207:
  ; [sparrow-postgres.adb:845:10]
  ; ASSIGN Sent :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %sent_s12567  ; assignment
  br label %L1200
L1206:
  call void @__ada_reraise()
  unreachable
L1200:
  ret void
}


; ============================================================
; PROCEDURE Try_Read_Results
  ; [sparrow-postgres.adb:848:4]
; ============================================================
define void @sparrow__postgres__try_read_results_s2409671110(ptr nonnull noalias dereferenceable(643) %p0, ptr nonnull noalias nocapture %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2, i8 %p3) personality ptr @__ada_personality {
entry:
  %keep_earlier_s12571 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %got_s12572 = alloca {ptr, ptr}
  %t40 = alloca i64  ; element index
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t134 = alloca ptr
  %t229 = alloca i32
  %t239 = alloca i64  ; element index
  %a.bounds.slot.329 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1209, label %L1208, !prof !1  ; stack extent probe
L1208:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1209
L1209:
  %this_s12568 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %results_s12569 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %received_s12570 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store i8 %p3, ptr %keep_earlier_s12571
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:851:7]
  ; VAR Got : {ptr, ptr}
  %t8 = load {ptr, ptr}, ptr %results_s12569
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t13 = load {ptr, ptr}, ptr %results_s12569
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.14, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = icmp slt i32 %a1.first, 1
  %t20 = icmp sgt i32 %a1.last, 2147483647
  %t21 = or i1 %t19, %t20
  %t22 = icmp sle i32 %a1.first, %a1.last
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L1210, label %L1211, !prof !0
L1210:
  br label %L1212
L1212:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; index range not compatible with index subtype
  unreachable
L1211:
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = mul i64 %t30, 27
  %t32 = icmp ugt i64 %t31, 2147483647
  br i1 %t32, label %L1213, label %L1214, !prof !0
L1213:
  br label %L1215
L1215:
  %t33 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t33)  ; array object size exceeds INTEGER range
  unreachable
L1214:
  %stack.now.34 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.35 = ptrtoint ptr %stack.now.34 to i64
  %frame.reaches = sub i64 %stack.now.addr.35, %t31  ; where this frame reaches
  %stack.floor.37 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.38 = icmp ugt i64 %frame.reaches, %stack.floor.37
  br i1 %stack.fits.38, label %L1217, label %L1216, !prof !1  ; stack extent probe
L1216:
  call void @__ada_stack_check(i64 %t31)  ; storage exhaustion check
  br label %L1217
L1217:
  %t39 = alloca i8, i64 %t31, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t39)
  %t42 = icmp uge i64 0, %t30
  br i1 %t42, label %L1221, label %L1218, !prof !5  ; -> loop.exit / loop.init
L1218:
  store i64 0, ptr %t40
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1219
L1219:
  %t44 = load i64, ptr %t40
  %t45 = mul i64 %t44, 27
  %t46 = getelementptr i8, ptr %t39, i64 %t45
  %t48 = getelementptr i8, ptr %t46, i64 0  ; Succeeded default
  store i8 0, ptr %t48
  %t52 = sext i32 1 to i64
  %t53 = sext i32 5 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t60 = sext i32 1 to i64
  %t61 = sext i32 5 to i64
  %t62 = sub i64 %t61, %t60
  %t63 = add i64 %t62, 1
  %t64 = icmp sgt i64 %t60, %t61
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = sext i32 1 to i64
  %t67 = sext i32 5 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t72 = sext i32 1 to i64
  %t73 = sext i32 5 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = icmp ne i64 %t71, 0
  %t79 = icmp ne i64 %t57, 0
  %t80 = or i1 %t78, %t79
  %t81 = icmp ne i64 %t65, %t77
  %t82 = and i1 %t81, %t80
  br i1 %t82, label %L1222, label %L1223, !prof !0
L1222:
  br label %L1212  ; length check failed
L1223:
  %t85 = icmp ne i32 1, 1
  br i1 %t85, label %L1224, label %L1225, !prof !0
L1224:
  br label %L1212  ; record component array default does not slide
L1225:
  %t86 = getelementptr i8, ptr %t46, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t86, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t87 = add i32 0, 1
  %t90 = icmp sge i32 %t87, 1
  %t91 = icmp sle i32 %t87, 2147483647
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L1227, label %L1226, !prof !1
L1226:
  br label %L1212  ; bound check
L1227:
  %t93 = getelementptr i8, ptr %t46, i64 6  ; First_Field default
  store i32 %t87, ptr %t93
  %t94 = add i32 0, 0
  %t97 = icmp sge i32 %t94, 0
  %t98 = icmp sle i32 %t94, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L1229, label %L1228, !prof !1
L1228:
  br label %L1212  ; bound check
L1229:
  %t100 = getelementptr i8, ptr %t46, i64 10  ; Row_Count default
  store i32 %t94, ptr %t100
  %t101 = add i32 0, 0
  %t104 = icmp sge i32 %t101, 0
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L1231, label %L1230, !prof !1
L1230:
  br label %L1212  ; bound check
L1231:
  %t107 = getelementptr i8, ptr %t46, i64 14  ; Column_Count default
  store i32 %t101, ptr %t107
  %t108 = add i32 0, 0
  %t111 = icmp sge i32 %t108, 0
  %t112 = icmp sle i32 %t108, 2147483647
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L1233, label %L1232, !prof !1
L1232:
  br label %L1212  ; bound check
L1233:
  %t114 = getelementptr i8, ptr %t46, i64 18  ; Affected_Rows default
  store i32 %t108, ptr %t114
  %t115 = add i32 0, 0
  %t118 = icmp sge i32 %t115, 0
  %t119 = icmp sle i32 %t115, 2147483647
  %t120 = and i1 %t118, %t119
  br i1 %t120, label %L1235, label %L1234, !prof !1
L1234:
  br label %L1212  ; bound check
L1235:
  %t121 = getelementptr i8, ptr %t46, i64 22  ; First_Name default
  store i32 %t115, ptr %t121
  %t123 = getelementptr i8, ptr %t46, i64 26  ; As_Text default
  store i8 0, ptr %t123
  br label %L1220
L1220:
  %t126 = add nuw i64 %t44, 1
  store i64 %t126, ptr %t40
  %t127 = icmp ult i64 %t126, %t30
  br i1 %t127, label %L1219, label %L1221
L1221:
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.129
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.130
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %got_s12572
  ; -- setup exception handler for statement part
  %t133 = call ptr @__ada_master_current()
  store ptr %t133, ptr %t134
  br label %L1237
L1239:
  %t135 = load ptr, ptr %t134
  call void @__ada_master_unwind(ptr %t135)
  br label %L1238
L1237:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-postgres.adb:853:7]
  ; CALL Read_Results
  ; apply Read_Results (procedure)
  %t138 = load i8, ptr %keep_earlier_s12571, !range !8
  invoke void @sparrow__postgres__read_results_s2329365893(ptr %this_s12568, ptr %got_s12572, i8 %t138)
          to label %L1241 unwind label %L1240
L1241:
  ; [sparrow-postgres.adb:854:7]
  ; ASSIGN Results :=
  %t139 = load {ptr, ptr}, ptr %results_s12569
  %t140 = load {ptr, ptr}, ptr %got_s12572
  %a.data = extractvalue {ptr, ptr} %t139, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = sext i32 %a1.first.144 to i64
  %t148 = sext i32 %a1.last.146 to i64
  %t149 = sub i64 %t148, %t147
  %t150 = add i64 %t149, 1
  %t151 = icmp sgt i64 %t147, %t148
  %t152 = select i1 %t151, i64 0, i64 %t150
  %t153 = icmp slt i64 %t152, 0
  %t154 = select i1 %t153, i64 0, i64 %t152
  %t155 = mul i64 %t154, 27  ; * element size
  %a.bounds.156 = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.158 = load i32, ptr %a1.first.addr.157
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.160 = load i32, ptr %a1.last.addr.159
  %t161 = sext i32 %a1.first.158 to i64
  %t162 = sext i32 %a1.last.160 to i64
  %t163 = sub i64 %t162, %t161
  %t164 = add i64 %t163, 1
  %t165 = icmp sgt i64 %t161, %t162
  %t166 = select i1 %t165, i64 0, i64 %t164
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.168 = load i32, ptr %a1.first.addr.167
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.170 = load i32, ptr %a1.last.addr.169
  %t171 = sext i32 %a1.first.168 to i64
  %t172 = sext i32 %a1.last.170 to i64
  %t173 = sub i64 %t172, %t171
  %t174 = add i64 %t173, 1
  %t175 = icmp sgt i64 %t171, %t172
  %t176 = select i1 %t175, i64 0, i64 %t174
  %a1.first.addr.177 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.178 = load i32, ptr %a1.first.addr.177
  %a1.last.addr.179 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.180 = load i32, ptr %a1.last.addr.179
  %t181 = sext i32 %a1.first.178 to i64
  %t182 = sext i32 %a1.last.180 to i64
  %t183 = sub i64 %t182, %t181
  %t184 = add i64 %t183, 1
  %t185 = icmp sgt i64 %t181, %t182
  %t186 = select i1 %t185, i64 0, i64 %t184
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = sext i32 %a1.first.188 to i64
  %t192 = sext i32 %a1.last.190 to i64
  %t193 = sub i64 %t192, %t191
  %t194 = add i64 %t193, 1
  %t195 = icmp sgt i64 %t191, %t192
  %t196 = select i1 %t195, i64 0, i64 %t194
  %t197 = icmp ne i64 %t176, 0
  %t198 = icmp ne i64 %t196, 0
  %t199 = or i1 %t197, %t198
  %t200 = icmp ne i64 %t166, %t186
  %t201 = and i1 %t200, %t199
  br i1 %t201, label %L1242, label %L1243, !prof !0
L1242:
  %t202 = ptrtoint ptr @__exc.constraint_error to i64
  %t203 = inttoptr i64 %t202 to ptr
  store ptr %t203, ptr @__current_exception  ; length check failed
  %t204 = load ptr, ptr @__pending_detail
  store ptr %t204, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1239
L1243:
  %a.data.205 = extractvalue {ptr, ptr} %t140, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.205, i64 %t155, i1 false)
  ; [sparrow-postgres.adb:855:7]
  ; ASSIGN Received :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %received_s12570  ; assignment
  ; -- normal exit: leave the protected frame
  br label %L1236
L1240:
  %t208 = landingpad { ptr, i32 }
          cleanup
  br label %L1239
L1238:
  ; -- EXCEPTION handler entry (L1238)
  %t209 = call i64 @__ada_current_exception()
  %t210 = ptrtoint ptr @__exc.sparrow__postgres__connection_error to i64
  %t211 = icmp eq i64 %t209, %t210
  br i1 %t211, label %L1245, label %L1244
L1245:
  ; [sparrow-postgres.adb:858:10]
  ; ASSIGN Results :=
  %t212 = load {ptr, ptr}, ptr %results_s12569
  %a.bounds.213 = extractvalue {ptr, ptr} %t212, 1
  %a1.first.addr.214 = getelementptr inbounds i32, ptr %a.bounds.213, i32 0
  %a1.first.215 = load i32, ptr %a1.first.addr.214
  %a1.last.addr.216 = getelementptr inbounds i32, ptr %a.bounds.213, i32 1
  %a1.last.217 = load i32, ptr %a1.last.addr.216
  %t218 = sext i32 %a1.first.215 to i64
  %t219 = sext i32 %a1.last.217 to i64
  %t220 = sub i64 %t219, %t218
  %t221 = add i64 %t220, 1
  %t222 = icmp sgt i64 %t218, %t219
  %t223 = select i1 %t222, i64 0, i64 %t221
  %t224 = mul i64 %t223, 27
  %t225 = icmp slt i64 %t224, 0
  %t226 = select i1 %t225, i64 0, i64 %t224
  %t227 = icmp ugt i64 %t226, 2147483647
  br i1 %t227, label %L1246, label %L1247, !prof !0
L1246:
  br label %L1215  ; aggregate size exceeds INTEGER range
L1247:
  %t228 = call ptr @__ada_sec_stack_alloc(i64 %t226)  ; an actual too large to trust to the stack
  %t230 = icmp sgt i32 %a1.first.215, %a1.last.217
  br i1 %t230, label %L1251, label %L1248, !prof !5  ; -> loop.exit / loop.init
L1248:
  store i32 %a1.first.215, ptr %t229
  %iteration.mark.231 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1249
L1249:
  %t232 = load i32, ptr %t229
  %t233 = sub i32 %t232, %a1.first.215
  %t234 = sext i32 %t233 to i64
  %t235 = mul i64 %t234, 27
  %t236 = getelementptr i8, ptr %t228, i64 %t235
  call void @llvm.memset.p0.i64(ptr %t236, i8 0, i64 27, i1 false)  ; array defaults
  %t241 = icmp uge i64 0, 1
  br i1 %t241, label %L1255, label %L1252, !prof !5  ; -> loop.exit / loop.init
L1252:
  store i64 0, ptr %t239
  %iteration.mark.242 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1253
L1253:
  %t243 = load i64, ptr %t239
  %t244 = mul i64 %t243, 27
  %t245 = getelementptr i8, ptr %t236, i64 %t244
  %t247 = getelementptr i8, ptr %t245, i64 0  ; Succeeded default
  store i8 0, ptr %t247
  %t251 = sext i32 1 to i64
  %t252 = sext i32 5 to i64
  %t253 = sub i64 %t252, %t251
  %t254 = add i64 %t253, 1
  %t255 = icmp sgt i64 %t251, %t252
  %t256 = select i1 %t255, i64 0, i64 %t254
  %t259 = sext i32 1 to i64
  %t260 = sext i32 5 to i64
  %t261 = sub i64 %t260, %t259
  %t262 = add i64 %t261, 1
  %t263 = icmp sgt i64 %t259, %t260
  %t264 = select i1 %t263, i64 0, i64 %t262
  %t265 = sext i32 1 to i64
  %t266 = sext i32 5 to i64
  %t267 = sub i64 %t266, %t265
  %t268 = add i64 %t267, 1
  %t269 = icmp sgt i64 %t265, %t266
  %t270 = select i1 %t269, i64 0, i64 %t268
  %t271 = sext i32 1 to i64
  %t272 = sext i32 5 to i64
  %t273 = sub i64 %t272, %t271
  %t274 = add i64 %t273, 1
  %t275 = icmp sgt i64 %t271, %t272
  %t276 = select i1 %t275, i64 0, i64 %t274
  %t277 = icmp ne i64 %t270, 0
  %t278 = icmp ne i64 %t256, 0
  %t279 = or i1 %t277, %t278
  %t280 = icmp ne i64 %t264, %t276
  %t281 = and i1 %t280, %t279
  br i1 %t281, label %L1256, label %L1257, !prof !0
L1256:
  br label %L1212  ; length check failed
L1257:
  %t284 = icmp ne i32 1, 1
  br i1 %t284, label %L1258, label %L1259, !prof !0
L1258:
  br label %L1212  ; record component array default does not slide
L1259:
  %t285 = getelementptr i8, ptr %t245, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t285, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t286 = add i32 0, 1
  %t289 = icmp sge i32 %t286, 1
  %t290 = icmp sle i32 %t286, 2147483647
  %t291 = and i1 %t289, %t290
  br i1 %t291, label %L1261, label %L1260, !prof !1
L1260:
  br label %L1212  ; bound check
L1261:
  %t292 = getelementptr i8, ptr %t245, i64 6  ; First_Field default
  store i32 %t286, ptr %t292
  %t293 = add i32 0, 0
  %t296 = icmp sge i32 %t293, 0
  %t297 = icmp sle i32 %t293, 2147483647
  %t298 = and i1 %t296, %t297
  br i1 %t298, label %L1263, label %L1262, !prof !1
L1262:
  br label %L1212  ; bound check
L1263:
  %t299 = getelementptr i8, ptr %t245, i64 10  ; Row_Count default
  store i32 %t293, ptr %t299
  %t300 = add i32 0, 0
  %t303 = icmp sge i32 %t300, 0
  %t304 = icmp sle i32 %t300, 2147483647
  %t305 = and i1 %t303, %t304
  br i1 %t305, label %L1265, label %L1264, !prof !1
L1264:
  br label %L1212  ; bound check
L1265:
  %t306 = getelementptr i8, ptr %t245, i64 14  ; Column_Count default
  store i32 %t300, ptr %t306
  %t307 = add i32 0, 0
  %t310 = icmp sge i32 %t307, 0
  %t311 = icmp sle i32 %t307, 2147483647
  %t312 = and i1 %t310, %t311
  br i1 %t312, label %L1267, label %L1266, !prof !1
L1266:
  br label %L1212  ; bound check
L1267:
  %t313 = getelementptr i8, ptr %t245, i64 18  ; Affected_Rows default
  store i32 %t307, ptr %t313
  %t314 = add i32 0, 0
  %t317 = icmp sge i32 %t314, 0
  %t318 = icmp sle i32 %t314, 2147483647
  %t319 = and i1 %t317, %t318
  br i1 %t319, label %L1269, label %L1268, !prof !1
L1268:
  br label %L1212  ; bound check
L1269:
  %t320 = getelementptr i8, ptr %t245, i64 22  ; First_Name default
  store i32 %t314, ptr %t320
  %t322 = getelementptr i8, ptr %t245, i64 26  ; As_Text default
  store i8 0, ptr %t322
  br label %L1254
L1254:
  %t325 = add nuw i64 %t243, 1
  store i64 %t325, ptr %t239
  %t326 = icmp ult i64 %t325, 1
  br i1 %t326, label %L1253, label %L1255
L1255:
  br label %L1250
L1250:
  %t327 = icmp eq i32 %t232, %a1.last.217
  br i1 %t327, label %L1251, label %L1270  ; -> loop.exit / loop.inc
L1270:
  %t328 = add nsw i32 %t232, 1
  store i32 %t328, ptr %t229
  br label %L1249
L1251:
  %a1.first.addr.330 = getelementptr inbounds i32, ptr %a.bounds.slot.329, i32 0
  store i32 %a1.first.215, ptr %a1.first.addr.330
  %a1.last.addr.331 = getelementptr inbounds i32, ptr %a.bounds.slot.329, i32 1
  store i32 %a1.last.217, ptr %a1.last.addr.331
  %fat.data.332 = insertvalue {ptr, ptr} undef, ptr %t228, 0
  %fat.333 = insertvalue {ptr, ptr} %fat.data.332, ptr %a.bounds.slot.329, 1
  %a.data.334 = extractvalue {ptr, ptr} %t212, 0
  %a.bounds.335 = extractvalue {ptr, ptr} %t212, 1
  %a1.first.addr.336 = getelementptr inbounds i32, ptr %a.bounds.335, i32 0
  %a1.first.337 = load i32, ptr %a1.first.addr.336
  %a1.last.addr.338 = getelementptr inbounds i32, ptr %a.bounds.335, i32 1
  %a1.last.339 = load i32, ptr %a1.last.addr.338
  %t340 = sext i32 %a1.first.337 to i64
  %t341 = sext i32 %a1.last.339 to i64
  %t342 = sub i64 %t341, %t340
  %t343 = add i64 %t342, 1
  %t344 = icmp sgt i64 %t340, %t341
  %t345 = select i1 %t344, i64 0, i64 %t343
  %t346 = icmp slt i64 %t345, 0
  %t347 = select i1 %t346, i64 0, i64 %t345
  %t348 = mul i64 %t347, 27  ; * element size
  %a.bounds.349 = extractvalue {ptr, ptr} %fat.333, 1
  %a1.first.addr.350 = getelementptr inbounds i32, ptr %a.bounds.349, i32 0
  %a1.first.351 = load i32, ptr %a1.first.addr.350
  %a1.last.addr.352 = getelementptr inbounds i32, ptr %a.bounds.349, i32 1
  %a1.last.353 = load i32, ptr %a1.last.addr.352
  %t354 = sext i32 %a1.first.351 to i64
  %t355 = sext i32 %a1.last.353 to i64
  %t356 = sub i64 %t355, %t354
  %t357 = add i64 %t356, 1
  %t358 = icmp sgt i64 %t354, %t355
  %t359 = select i1 %t358, i64 0, i64 %t357
  %a1.first.addr.360 = getelementptr inbounds i32, ptr %a.bounds.349, i32 0
  %a1.first.361 = load i32, ptr %a1.first.addr.360
  %a1.last.addr.362 = getelementptr inbounds i32, ptr %a.bounds.349, i32 1
  %a1.last.363 = load i32, ptr %a1.last.addr.362
  %t364 = sext i32 %a1.first.361 to i64
  %t365 = sext i32 %a1.last.363 to i64
  %t366 = sub i64 %t365, %t364
  %t367 = add i64 %t366, 1
  %t368 = icmp sgt i64 %t364, %t365
  %t369 = select i1 %t368, i64 0, i64 %t367
  %a1.first.addr.370 = getelementptr inbounds i32, ptr %a.bounds.335, i32 0
  %a1.first.371 = load i32, ptr %a1.first.addr.370
  %a1.last.addr.372 = getelementptr inbounds i32, ptr %a.bounds.335, i32 1
  %a1.last.373 = load i32, ptr %a1.last.addr.372
  %t374 = sext i32 %a1.first.371 to i64
  %t375 = sext i32 %a1.last.373 to i64
  %t376 = sub i64 %t375, %t374
  %t377 = add i64 %t376, 1
  %t378 = icmp sgt i64 %t374, %t375
  %t379 = select i1 %t378, i64 0, i64 %t377
  %a1.first.addr.380 = getelementptr inbounds i32, ptr %a.bounds.335, i32 0
  %a1.first.381 = load i32, ptr %a1.first.addr.380
  %a1.last.addr.382 = getelementptr inbounds i32, ptr %a.bounds.335, i32 1
  %a1.last.383 = load i32, ptr %a1.last.addr.382
  %t384 = sext i32 %a1.first.381 to i64
  %t385 = sext i32 %a1.last.383 to i64
  %t386 = sub i64 %t385, %t384
  %t387 = add i64 %t386, 1
  %t388 = icmp sgt i64 %t384, %t385
  %t389 = select i1 %t388, i64 0, i64 %t387
  %t390 = icmp ne i64 %t369, 0
  %t391 = icmp ne i64 %t389, 0
  %t392 = or i1 %t390, %t391
  %t393 = icmp ne i64 %t359, %t379
  %t394 = and i1 %t393, %t392
  br i1 %t394, label %L1271, label %L1272, !prof !0
L1271:
  br label %L1212  ; length check failed
L1272:
  %a.data.395 = extractvalue {ptr, ptr} %fat.333, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data.334, ptr %a.data.395, i64 %t348, i1 false)
  ; [sparrow-postgres.adb:859:10]
  ; ASSIGN Received :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %received_s12570  ; assignment
  br label %L1236
L1244:
  call void @__ada_reraise()
  unreachable
L1236:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Last_Failure
  ; [sparrow-postgres.adb:862:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__last_failure_s3270646737(ptr nonnull readonly dereferenceable(643) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12573 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:862:73]
  ; RETURN from Last_Failure
  %t6 = getelementptr i8, ptr %this_s12573, i64 106  ; field
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %this_s12573, i64 618  ; field
  %t10 = load i32, ptr %t9  ; .Reason_Length
  %t13 = icmp slt i32 %t7, 1
  %t14 = icmp sgt i32 %t7, 512
  %t15 = or i1 %t13, %t14
  %t16 = icmp slt i32 %t10, 1
  %t17 = or i1 %t15, %t16
  %t18 = icmp sgt i32 %t10, 512
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %t7, %t10
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L1275, label %L1276, !prof !0
L1275:
  br label %L1277
L1277:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; slice bound outside array
  unreachable
L1276:
  %t23 = sub i32 %t7, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t6, i32 %t23  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t7, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t10, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.34
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = mul i64 %t41, 1
  %a.block.bytes = add i64 %t42, 8  ; bounds and elements together
  %a.bounds.44 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.45 = getelementptr i8, ptr %a.bounds.44, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.44, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.45, ptr %a.data, i64 %t42, i1 false)
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %a.data.45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr %a.bounds.44, 1
  ret {ptr, ptr} %fat.47
}


; ============================================================
; FUNCTION Data
  ; [sparrow-postgres.adb:867:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr nonnull readonly nocapture dereferenceable(643) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %this_s12575 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:868:7]
  ; RETURN from Data
  ; [sparrow-postgres.adb:868:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %this_s12575, i64 29  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t7  ; .Data
  %t9 = inttoptr i64 0 to ptr
  %t11 = extractvalue {ptr, ptr} %t8, 0
  %t10 = icmp eq ptr %t11, %t9
  %t12 = zext i1 %t10 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L1281, label %L1282  ; IF expression condition
L1281:
  %t14 = getelementptr [0 x i8], ptr @.str44, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd59, 1
  br label %L1283
L1283:
  br label %L1280
L1282:
  %t18 = getelementptr i8, ptr %this_s12575, i64 29  ; field
  %t19 = getelementptr i8, ptr %t18, i64 0  ; field
  %t20 = load {ptr, ptr}, ptr %t19  ; .Data
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t27 = icmp eq ptr %a.data, null
  br i1 %t27, label %L1284, label %L1285, !prof !0
L1284:
  br label %L1286
L1286:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; access check (null dereference)
  unreachable
L1285:
  %t29 = add i32 0, 1
  %t31 = getelementptr i8, ptr %this_s12575, i64 29  ; field
  %t32 = getelementptr i8, ptr %t31, i64 16  ; field
  %t33 = load i32, ptr %t32  ; .Length
  %t34 = icmp slt i32 %t29, %a1.first
  %t35 = icmp sgt i32 %t29, %a1.last
  %t36 = or i1 %t34, %t35
  %t37 = icmp slt i32 %t33, %a1.first
  %t38 = or i1 %t36, %t37
  %t39 = icmp sgt i32 %t33, %a1.last
  %t40 = or i1 %t38, %t39
  %t41 = icmp sle i32 %t29, %t33
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L1287, label %L1288, !prof !0
L1287:
  br label %L1286  ; slice bound outside array
L1288:
  %t43 = sub i32 %t29, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t43  ; &A (slice'FIRST)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t29, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t33, ptr %a1.last.addr.47
  %fat.data.48 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.49 = insertvalue {ptr, ptr} %fat.data.48, ptr %a.bounds.slot, 1
  br label %L1289
L1289:
  br label %L1280
L1280:
  %t50 = phi {ptr, ptr} [ %fat, %L1283 ], [ %fat.49, %L1289 ]
  %a.data.51 = extractvalue {ptr, ptr} %t50, 0
  %a.bounds.52 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %t57 = sext i32 %a1.first.54 to i64
  %t58 = sext i32 %a1.last.56 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = mul i64 %t62, 1
  %a.block.bytes = add i64 %t63, 8  ; bounds and elements together
  %a.bounds.65 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.66 = getelementptr i8, ptr %a.bounds.65, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.65, ptr %a.bounds.52, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.66, ptr %a.data.51, i64 %t63, i1 false)
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %a.data.66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr %a.bounds.65, 1
  ret {ptr, ptr} %fat.68
}


; ============================================================
; FUNCTION Wire
  ; [sparrow-postgres.adb:870:4]
; ============================================================
define i64 @sparrow__postgres__wire_s3559285325(ptr nonnull readonly nocapture dereferenceable(8) %p0) inlinehint nounwind uwtable {
entry:
  %item_s12577 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:870:84]
  ; RETURN from Wire
  ; apply Field (type conversion)
  %t6 = load i64, ptr %item_s12577, align 1  ; the result travels in registers
  ret i64 %t6
}


; ============================================================
; FUNCTION Column_Of
  ; [sparrow-postgres.adb:872:4]
; ============================================================
define i32 @sparrow__postgres__column_of_s2675760035(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(27) %p1, {ptr, ptr} %p2) {
entry:
  %name_s12580 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %column_s12581 = alloca i32  ; loop parameter
  %ss.mark.34 = alloca { ptr, i64, i64 }
  %ss.mark.36 = alloca { ptr, i64, i64 }
  %index_s12582 = alloca i32
  %t114 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1293, label %L1292, !prof !1  ; stack extent probe
L1292:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1293
L1293:
  %this_s12578 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12579 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s12580
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:874:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %result_s12579, i64 22  ; field
  %t9 = load i32, ptr %t8  ; .First_Name
  %t10 = add i32 0, 0
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check1297
Lorelse_check1297:
  br i1 %t13, label %Lorelse_done1296, label %Lorelse_right1295
Lorelse_right1295:
  %t15 = getelementptr i8, ptr %this_s12578, i64 50  ; field
  %t16 = load {ptr, ptr}, ptr %t15  ; .Fields
  %t17 = inttoptr i64 0 to ptr
  %t19 = extractvalue {ptr, ptr} %t16, 0
  %t18 = icmp eq ptr %t19, %t17
  %t20 = zext i1 %t18 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_merge1298
Lorelse_merge1298:
  br label %Lorelse_done1296
Lorelse_done1296:
  %t22 = phi i1 [ true, %Lorelse_check1297 ], [ %t21, %Lorelse_merge1298 ]
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L1299, label %L1300  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1299:
  ; [sparrow-postgres.adb:875:10]
  ; RETURN from Column_Of
  %t25 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t25
L1300:
  br label %L1294
  ; -- END IF
L1294:
  ; [sparrow-postgres.adb:877:7]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t27 = add i32 0, 1
  %t29 = getelementptr i8, ptr %result_s12579, i64 14  ; field
  %t30 = load i32, ptr %t29  ; .Column_Count
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null = icmp sgt i32 %t27, %t30
  br i1 %Column.range.null, label %L1304, label %L1301, !prof !5  ; -> loop.exit / loop.init
L1301:
  store i32 %t27, ptr %column_s12581
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1302
L1302:
  %t33 = load i32, ptr %column_s12581
  %ss.mark.entry.35 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.35, ptr %ss.mark.34
  ; [sparrow-postgres.adb:878:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.37 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.37, ptr %ss.mark.36
  ; [sparrow-postgres.adb:879:13]
  ; CONST Index : i32
  %t39 = getelementptr i8, ptr %result_s12579, i64 22  ; field
  %t40 = load i32, ptr %t39  ; .First_Name
  %t41 = load i32, ptr %column_s12581, !range !7
  %t43 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t40, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L1305, label %L1306, !prof !0
L1305:
  br label %L1307
L1307:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; arithmetic overflow
  unreachable
L1306:
  %t47 = add i32 0, 1
  %t49 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t44, i32 %t47)
  %t50 = extractvalue {i32, i1} %t49, 0
  %t51 = extractvalue {i32, i1} %t49, 1
  br i1 %t51, label %L1308, label %L1309, !prof !0
L1308:
  br label %L1307  ; arithmetic overflow
L1309:
  store i32 %t50, ptr %index_s12582
  ; [sparrow-postgres.adb:881:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t52 = load i32, ptr %index_s12582, !range !7
  %t54 = getelementptr i8, ptr %this_s12578, i64 66  ; field
  %t55 = load i32, ptr %t54  ; .Field_Count
  %t56 = icmp sgt i32 %t52, %t55
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L1311, label %L1310
L1311:
  br label %L1304
L1310:
  ; [sparrow-postgres.adb:882:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Bytes (function)
  %t61 = getelementptr i8, ptr %this_s12578, i64 50  ; field
  %t62 = load {ptr, ptr}, ptr %t61  ; .Fields
  %a.data = extractvalue {ptr, ptr} %t62, 0
  %a.bounds = extractvalue {ptr, ptr} %t62, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t69 = icmp eq ptr %a.data, null
  br i1 %t69, label %L1313, label %L1314, !prof !0
L1313:
  br label %L1307  ; access check (null dereference)
L1314:
  %t70 = load i32, ptr %index_s12582, !range !7
  %a.last = sext i32 %t70 to i64
  %t72 = sext i32 %a1.first to i64
  %t73 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t72  ; index - first
  %t75 = sub i64 %t73, %t72
  %t76 = add i64 %t75, 1
  %t77 = icmp slt i64 %t76, 1
  %index.room = select i1 %t77, i64 0, i64 %t76  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1315, label %L1316, !prof !0
L1315:
  br label %L1307  ; index check failed
L1316:
  %t80 = sext i32 %t70 to i64
  %t81 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t80, %t81  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t84 = call {ptr, ptr} @sparrow__postgres__bytes_s2699256703(ptr %this_s12578, ptr %a.elt.addr)
  %t85 = load {ptr, ptr}, ptr %name_s12580
  %a.bounds.86 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %a.bounds.97 = extractvalue {ptr, ptr} %t85, 1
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
  %t108 = icmp eq i64 %t96, %t107
  %a.data.109 = extractvalue {ptr, ptr} %t84, 0
  %a.data.110 = extractvalue {ptr, ptr} %t85, 0
  %t111 = icmp eq i64 %t96, 0
  %t112 = icmp eq i64 %t107, 0
  %t113 = and i1 %t111, %t112
  store i1 %t108, ptr %t114
  br i1 %t108, label %L1317, label %L1318
L1317:
  %t115 = call i32 @memcmp (ptr %a.data.109, ptr %a.data.110, i64 %t96)
  %t116 = icmp eq i32 %t115, 0
  store i1 %t116, ptr %t114
  br label %L1318
L1318:
  %t117 = load i1, ptr %t114
  %t118 = or i1 %t113, %t117
  %t119 = zext i1 %t118 to i8
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L1319, label %L1320  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1319:
  ; [sparrow-postgres.adb:883:16]
  ; RETURN from Column_Of
  %t121 = load i32, ptr %column_s12581, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held.122 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.122)  ; leaving every secondary stack master
  ret i32 %t121
L1320:
  br label %L1312
  ; -- END IF
L1312:
  %ss.mark.held.123 = load { ptr, i64, i64 }, ptr %ss.mark.36
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.123)  ; secondary stack master left
  %ss.mark.held.124 = load { ptr, i64, i64 }, ptr %ss.mark.34
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.124)  ; secondary stack master left
  br label %L1303
L1303:
  %Column.at.last = icmp eq i32 %t33, %t30
  br i1 %Column.at.last, label %L1304, label %L1321  ; -> loop.exit / loop.inc
L1321:
  %t126 = add nsw i32 %t33, 1
  store i32 %t126, ptr %column_s12581
  br label %L1302
L1304:
  ; [sparrow-postgres.adb:887:7]
  ; RETURN from Column_Of
  %t127 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held.128 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.128)  ; leaving every secondary stack master
  ret i32 %t127
}


; ============================================================
; FUNCTION Column_Name
  ; [sparrow-postgres.adb:890:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__column_name_s3643099979(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(27) %p1, i32 %p2) {
entry:
  %column_s12585 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1323, label %L1322, !prof !1  ; stack extent probe
L1322:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1323
L1323:
  %this_s12583 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12584 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %column_s12585
  ; [sparrow-postgres.adb:892:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %result_s12584, i64 22  ; field
  %t7 = load i32, ptr %t6  ; .First_Name
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check1327
Lorelse_check1327:
  br i1 %t11, label %Lorelse_done1326, label %Lorelse_right1325
Lorelse_right1325:
  %t13 = getelementptr i8, ptr %this_s12583, i64 50  ; field
  %t14 = load {ptr, ptr}, ptr %t13  ; .Fields
  %t15 = inttoptr i64 0 to ptr
  %t17 = extractvalue {ptr, ptr} %t14, 0
  %t16 = icmp eq ptr %t17, %t15
  %t18 = zext i1 %t16 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Lorelse_merge1328
Lorelse_merge1328:
  br label %Lorelse_done1326
Lorelse_done1326:
  %t20 = phi i1 [ true, %Lorelse_check1327 ], [ %t19, %Lorelse_merge1328 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Lorelse_check1331
Lorelse_check1331:
  br i1 %t22, label %Lorelse_done1330, label %Lorelse_right1329
Lorelse_right1329:
  %t23 = load i32, ptr %column_s12585, !range !10
  %t25 = getelementptr i8, ptr %result_s12584, i64 14  ; field
  %t26 = load i32, ptr %t25  ; .Column_Count
  %t27 = icmp sgt i32 %t23, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge1332
Lorelse_merge1332:
  br label %Lorelse_done1330
Lorelse_done1330:
  %t30 = phi i1 [ true, %Lorelse_check1331 ], [ %t29, %Lorelse_merge1332 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Lorelse_check1335
Lorelse_check1335:
  br i1 %t32, label %Lorelse_done1334, label %Lorelse_right1333
Lorelse_right1333:
  %t34 = getelementptr i8, ptr %result_s12584, i64 22  ; field
  %t35 = load i32, ptr %t34  ; .First_Name
  %t36 = load i32, ptr %column_s12585, !range !10
  %t38 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t35, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L1336, label %L1337, !prof !0
L1336:
  br label %L1338
L1338:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t41)  ; arithmetic overflow
  unreachable
L1337:
  %t42 = add i32 0, 1
  %t44 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t39, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L1339, label %L1340, !prof !0
L1339:
  br label %L1338  ; arithmetic overflow
L1340:
  %t48 = getelementptr i8, ptr %this_s12583, i64 66  ; field
  %t49 = load i32, ptr %t48  ; .Field_Count
  %t50 = icmp sgt i32 %t45, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Lorelse_merge1341
Lorelse_merge1341:
  br label %Lorelse_done1334
Lorelse_done1334:
  %t53 = phi i1 [ true, %Lorelse_check1335 ], [ %t52, %Lorelse_merge1341 ]
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L1342, label %L1343  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1342:
  ; [sparrow-postgres.adb:895:10]
  ; RETURN from Column_Name
  %t56 = getelementptr [0 x i8], ptr @.str45, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd60, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t65 = sext i32 %a1.first to i64
  %t66 = sext i32 %a1.last to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t71 = mul i64 %t70, 1
  %a.block.bytes = add i64 %t71, 8  ; bounds and elements together
  %a.bounds.73 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.74 = getelementptr i8, ptr %a.bounds.73, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.73, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.74, ptr %a.data, i64 %t71, i1 false)
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %a.data.74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr %a.bounds.73, 1
  ret {ptr, ptr} %fat.76
L1343:
  br label %L1324
  ; -- END IF
L1324:
  ; [sparrow-postgres.adb:897:7]
  ; RETURN from Column_Name
  ; apply Bytes (function)
  %t79 = getelementptr i8, ptr %this_s12583, i64 50  ; field
  %t80 = load {ptr, ptr}, ptr %t79  ; .Fields
  %a.data.81 = extractvalue {ptr, ptr} %t80, 0
  %a.bounds.82 = extractvalue {ptr, ptr} %t80, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = icmp eq ptr %a.data.81, null
  br i1 %t87, label %L1344, label %L1345, !prof !0
L1344:
  br label %L1338  ; access check (null dereference)
L1345:
  %t89 = getelementptr i8, ptr %result_s12584, i64 22  ; field
  %t90 = load i32, ptr %t89  ; .First_Name
  %t91 = load i32, ptr %column_s12585, !range !10
  %t93 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t90, i32 %t91)
  %t94 = extractvalue {i32, i1} %t93, 0
  %t95 = extractvalue {i32, i1} %t93, 1
  br i1 %t95, label %L1346, label %L1347, !prof !0
L1346:
  br label %L1338  ; arithmetic overflow
L1347:
  %t96 = add i32 0, 1
  %t98 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t94, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L1348, label %L1349, !prof !0
L1348:
  br label %L1338  ; arithmetic overflow
L1349:
  %a.last = sext i32 %t99 to i64
  %t102 = sext i32 %a1.first.84 to i64
  %t103 = sext i32 %a1.last.86 to i64
  %index.offset = sub i64 %a.last, %t102  ; index - first
  %t105 = sub i64 %t103, %t102
  %t106 = add i64 %t105, 1
  %t107 = icmp slt i64 %t106, 1
  %index.room = select i1 %t107, i64 0, i64 %t106  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1350, label %L1351, !prof !0
L1350:
  br label %L1338  ; index check failed
L1351:
  %t110 = sext i32 %t99 to i64
  %t111 = sext i32 %a1.first.84 to i64
  %elt.offset = sub nsw i64 %t110, %t111  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr %a.data.81, i64 %elt.offset  ; &A (I) (composite component)
  %t114 = call {ptr, ptr} @sparrow__postgres__bytes_s2699256703(ptr %this_s12583, ptr %a.elt.addr)
  %a.data.115 = extractvalue {ptr, ptr} %t114, 0
  %a.bounds.116 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t121 = sext i32 %a1.first.118 to i64
  %t122 = sext i32 %a1.last.120 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %t127 = mul i64 %t126, 1
  %a.block.bytes.128 = add i64 %t127, 8  ; bounds and elements together
  %a.bounds.129 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.128)
  %a.data.130 = getelementptr i8, ptr %a.bounds.129, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.129, ptr %a.bounds.116, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.130, ptr %a.data.115, i64 %t127, i1 false)
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %a.data.130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr %a.bounds.129, 1
  ret {ptr, ptr} %fat.132
}


; ============================================================
; FUNCTION Column_Type
  ; [sparrow-postgres.adb:900:4]
; ============================================================
define i32 @sparrow__postgres__column_type_s2821901784(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(27) %p1, i32 %p2) {
entry:
  %column_s12588 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.67 = alloca { ptr, i64, i64 }
  %word_s12589 = alloca {ptr, ptr}
  %result_type_s12590 = alloca i32
  %symbol__component_s12591 = alloca ptr  ; the component this iteration names
  %t115 = alloca i64  ; which component the iteration is at
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1353, label %L1352, !prof !1  ; stack extent probe
L1352:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1353
L1353:
  %this_s12586 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12587 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %column_s12588
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:902:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %result_s12587, i64 22  ; field
  %t9 = load i32, ptr %t8  ; .First_Name
  %t10 = add i32 0, 0
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Lorelse_check1357
Lorelse_check1357:
  br i1 %t13, label %Lorelse_done1356, label %Lorelse_right1355
Lorelse_right1355:
  %t15 = getelementptr i8, ptr %this_s12586, i64 50  ; field
  %t16 = load {ptr, ptr}, ptr %t15  ; .Fields
  %t17 = inttoptr i64 0 to ptr
  %t19 = extractvalue {ptr, ptr} %t16, 0
  %t18 = icmp eq ptr %t19, %t17
  %t20 = zext i1 %t18 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_merge1358
Lorelse_merge1358:
  br label %Lorelse_done1356
Lorelse_done1356:
  %t22 = phi i1 [ true, %Lorelse_check1357 ], [ %t21, %Lorelse_merge1358 ]
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Lorelse_check1361
Lorelse_check1361:
  br i1 %t24, label %Lorelse_done1360, label %Lorelse_right1359
Lorelse_right1359:
  %t25 = load i32, ptr %column_s12588, !range !10
  %t27 = getelementptr i8, ptr %result_s12587, i64 14  ; field
  %t28 = load i32, ptr %t27  ; .Column_Count
  %t29 = icmp sgt i32 %t25, %t28
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Lorelse_merge1362
Lorelse_merge1362:
  br label %Lorelse_done1360
Lorelse_done1360:
  %t32 = phi i1 [ true, %Lorelse_check1361 ], [ %t31, %Lorelse_merge1362 ]
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br label %Lorelse_check1365
Lorelse_check1365:
  br i1 %t34, label %Lorelse_done1364, label %Lorelse_right1363
Lorelse_right1363:
  %t36 = getelementptr i8, ptr %result_s12587, i64 22  ; field
  %t37 = load i32, ptr %t36  ; .First_Name
  %t39 = getelementptr i8, ptr %result_s12587, i64 14  ; field
  %t40 = load i32, ptr %t39  ; .Column_Count
  %t42 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t37, i32 %t40)
  %t43 = extractvalue {i32, i1} %t42, 0
  %t44 = extractvalue {i32, i1} %t42, 1
  br i1 %t44, label %L1366, label %L1367, !prof !0
L1366:
  br label %L1368
L1368:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; arithmetic overflow
  unreachable
L1367:
  %t46 = load i32, ptr %column_s12588, !range !10
  %t48 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t43, i32 %t46)
  %t49 = extractvalue {i32, i1} %t48, 0
  %t50 = extractvalue {i32, i1} %t48, 1
  br i1 %t50, label %L1369, label %L1370, !prof !0
L1369:
  br label %L1368  ; arithmetic overflow
L1370:
  %t51 = add i32 0, 1
  %t53 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t49, i32 %t51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L1371, label %L1372, !prof !0
L1371:
  br label %L1368  ; arithmetic overflow
L1372:
  %t57 = getelementptr i8, ptr %this_s12586, i64 66  ; field
  %t58 = load i32, ptr %t57  ; .Field_Count
  %t59 = icmp sgt i32 %t54, %t58
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br label %Lorelse_merge1373
Lorelse_merge1373:
  br label %Lorelse_done1364
Lorelse_done1364:
  %t62 = phi i1 [ true, %Lorelse_check1365 ], [ %t61, %Lorelse_merge1373 ]
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L1374, label %L1375  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1374:
  ; [sparrow-postgres.adb:905:10]
  ; RETURN from Column_Type
  %t65 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Type_Oid
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t65
L1375:
  br label %L1354
  ; -- END IF
L1354:
  ; [sparrow-postgres.adb:907:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.68 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.68, ptr %ss.mark.67
  ; [sparrow-postgres.adb:908:10]
  ; CONST Word : {ptr, ptr}
  ; apply Bytes (function)
  %t71 = getelementptr i8, ptr %this_s12586, i64 50  ; field
  %t72 = load {ptr, ptr}, ptr %t71  ; .Fields
  %a.data = extractvalue {ptr, ptr} %t72, 0
  %a.bounds = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t79 = icmp eq ptr %a.data, null
  br i1 %t79, label %L1376, label %L1377, !prof !0
L1376:
  br label %L1368  ; access check (null dereference)
L1377:
  %t81 = getelementptr i8, ptr %result_s12587, i64 22  ; field
  %t82 = load i32, ptr %t81  ; .First_Name
  %t84 = getelementptr i8, ptr %result_s12587, i64 14  ; field
  %t85 = load i32, ptr %t84  ; .Column_Count
  %t87 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t82, i32 %t85)
  %t88 = extractvalue {i32, i1} %t87, 0
  %t89 = extractvalue {i32, i1} %t87, 1
  br i1 %t89, label %L1378, label %L1379, !prof !0
L1378:
  br label %L1368  ; arithmetic overflow
L1379:
  %t90 = load i32, ptr %column_s12588, !range !10
  %t92 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t88, i32 %t90)
  %t93 = extractvalue {i32, i1} %t92, 0
  %t94 = extractvalue {i32, i1} %t92, 1
  br i1 %t94, label %L1380, label %L1381, !prof !0
L1380:
  br label %L1368  ; arithmetic overflow
L1381:
  %t95 = add i32 0, 1
  %t97 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t93, i32 %t95)
  %t98 = extractvalue {i32, i1} %t97, 0
  %t99 = extractvalue {i32, i1} %t97, 1
  br i1 %t99, label %L1382, label %L1383, !prof !0
L1382:
  br label %L1368  ; arithmetic overflow
L1383:
  %a.last = sext i32 %t98 to i64
  %t101 = sext i32 %a1.first to i64
  %t102 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t101  ; index - first
  %t104 = sub i64 %t102, %t101
  %t105 = add i64 %t104, 1
  %t106 = icmp slt i64 %t105, 1
  %index.room = select i1 %t106, i64 0, i64 %t105  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1384, label %L1385, !prof !0
L1384:
  br label %L1368  ; index check failed
L1385:
  %t109 = sext i32 %t98 to i64
  %t110 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t109, %t110  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t113 = call {ptr, ptr} @sparrow__postgres__bytes_s2699256703(ptr %this_s12586, ptr %a.elt.addr)
  store {ptr, ptr} %t113, ptr %word_s12589  ; the object IS the result
  ; [sparrow-postgres.adb:909:10]
  ; VAR Result_Type : i32
  %t114 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Type_Oid
  store i32 %t114, ptr %result_type_s12590
  ; [sparrow-postgres.adb:911:10]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t116 = load {ptr, ptr}, ptr %word_s12589
  %a.data.117 = extractvalue {ptr, ptr} %t116, 0
  %a.bounds.118 = extractvalue {ptr, ptr} %t116, 1
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  %a1.first.120 = load i32, ptr %a1.first.addr.119
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.118, i32 1
  %a1.last.122 = load i32, ptr %a1.last.addr.121
  %t123 = sext i32 %a1.first.120 to i64
  %t124 = sext i32 %a1.last.122 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %Symbol.last = sub i64 %t128, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t128, 0
  br i1 %Symbol.none, label %L1389, label %L1386, !prof !5  ; -> loop.exit / loop.init
L1386:
  store i64 0, ptr %t115
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1387
L1387:
  %t133 = load i64, ptr %t115
  %a.elt.addr.134 = getelementptr inbounds i8, ptr %a.data.117, i64 %t133  ; &A (I)
  store ptr %a.elt.addr.134, ptr %symbol__component_s12591  ; the component this iteration names
  ; [sparrow-postgres.adb:912:13]
  ; ASSIGN Result_Type :=
  %t135 = load i32, ptr %result_type_s12590
  %t136 = add i32 0, 256
  %t138 = mul i32 %t135, %t136
  %t141 = load ptr, ptr %symbol__component_s12591  ; renamed address
  %t140 = load i8, ptr %t141
  %t142 = zext i8 %t140 to i32
  %t144 = add i32 %t138, %t142
  store i32 %t144, ptr %result_type_s12590  ; assignment
  br label %L1388
L1388:
  %t146 = icmp eq i64 %t133, %Symbol.last
  br i1 %t146, label %L1389, label %L1390  ; -> loop.exit / loop.inc
L1390:
  %t147 = add nsw i64 %t133, 1
  store i64 %t147, ptr %t115
  br label %L1387
L1389:
  ; [sparrow-postgres.adb:914:10]
  ; RETURN from Column_Type
  %t148 = load i32, ptr %result_type_s12590
  ; bound check omitted: the operands confine the value to Type_Oid
  %ss.mark.held.149 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.149)  ; leaving every secondary stack master
  ret i32 %t148
}


; ============================================================
; FUNCTION Field_At
  ; [sparrow-postgres.adb:918:4]
; ============================================================
define i64 @sparrow__postgres__field_at_s2300245703(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(27) %p1, i32 %p2, {ptr, ptr} %p3) inlinehint {
entry:
  %row_s12595 = alloca i32
  %column_s12596 = alloca {ptr, ptr}
  %t22 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1392, label %L1391, !prof !1  ; stack extent probe
L1391:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1392
L1392:
  %this_s12593 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12594 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %row_s12595
  store {ptr, ptr} %p3, ptr %column_s12596
  ; [sparrow-postgres.adb:919:16]
  ; RETURN from Field_At
  ; apply Field_At (function)
  %t7 = load i32, ptr %row_s12595, !range !10
  %t9 = add i32 0, 1
  ; apply Column_Of (function)
  %t12 = load {ptr, ptr}, ptr %column_s12596
  %t13 = call i32 @sparrow__postgres__column_of_s2675760035(ptr %this_s12593, ptr %result_s12594, {ptr, ptr} %t12)
  %t14 = icmp sgt i32 %t9, %t13
  %t8 = select i1 %t14, i32 %t9, i32 %t13  ; 'MAX
  %t17 = icmp sge i32 %t8, 1
  %t18 = icmp sle i32 %t8, 2147483647
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L1394, label %L1393, !prof !1
L1393:
  br label %L1395
L1395:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L1394:
  %t21 = call i64 @sparrow__postgres__field_at_s2571443234(ptr %this_s12593, ptr %result_s12594, i32 %t7, i32 %t8)
  store i64 %t21, ptr %t22, align 8
  %t23 = load i64, ptr %t22, align 1  ; the result travels in registers
  ret i64 %t23
}


; ============================================================
; FUNCTION Field_At
  ; [sparrow-postgres.adb:921:4]
; ============================================================
define i64 @sparrow__postgres__field_at_s2571443234(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(27) %p1, i32 %p2, i32 %p3) {
entry:
  %row_s12599 = alloca i32
  %column_s12600 = alloca i32
  %index_s12601 = alloca i64
  %this_s12597 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %result_s12598 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %row_s12599
  store i32 %p3, ptr %column_s12600
  ; [sparrow-postgres.adb:922:7]
  ; CONST Index : i64
  ; apply Long (type conversion)
  %t6 = getelementptr i8, ptr %result_s12598, i64 6  ; field
  %t7 = load i32, ptr %t6  ; .First_Field
  ; bound check omitted: the operands confine the value to Long
  %t8 = sext i32 %t7 to i64
  ; apply Long (type conversion)
  %t9 = load i32, ptr %row_s12599, !range !10
  %t10 = add i32 0, 1
  %t12 = sub nsw i32 %t9, %t10  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 %t12 to i64
  ; apply Long (type conversion)
  %t15 = getelementptr i8, ptr %result_s12598, i64 14  ; field
  %t16 = load i32, ptr %t15  ; .Column_Count
  ; bound check omitted: the operands confine the value to Long
  %t17 = sext i32 %t16 to i64
  %t19 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t13, i64 %t17)
  %t20 = extractvalue {i64, i1} %t19, 0
  %t21 = extractvalue {i64, i1} %t19, 1
  br i1 %t21, label %L1398, label %L1399, !prof !0
L1398:
  br label %L1400
L1400:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; arithmetic overflow
  unreachable
L1399:
  %t24 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t8, i64 %t20)
  %t25 = extractvalue {i64, i1} %t24, 0
  %t26 = extractvalue {i64, i1} %t24, 1
  br i1 %t26, label %L1401, label %L1402, !prof !0
L1401:
  br label %L1400  ; arithmetic overflow
L1402:
  ; apply Long (type conversion)
  %t27 = load i32, ptr %column_s12600, !range !10
  %t28 = add i32 0, 1
  %t30 = sub nsw i32 %t27, %t28  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Long
  %t31 = sext i32 %t30 to i64
  %t33 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t25, i64 %t31)
  %t34 = extractvalue {i64, i1} %t33, 0
  %t35 = extractvalue {i64, i1} %t33, 1
  br i1 %t35, label %L1403, label %L1404, !prof !0
L1403:
  br label %L1400  ; arithmetic overflow
L1404:
  store i64 %t34, ptr %index_s12601
  ; [sparrow-postgres.adb:926:7]
  ; IF statement
  ; -- evaluate condition
  %t37 = getelementptr i8, ptr %this_s12597, i64 50  ; field
  %t38 = load {ptr, ptr}, ptr %t37  ; .Fields
  %t39 = inttoptr i64 0 to ptr
  %t41 = extractvalue {ptr, ptr} %t38, 0
  %t40 = icmp eq ptr %t41, %t39
  %t42 = zext i1 %t40 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Lorelse_check1408
Lorelse_check1408:
  br i1 %t43, label %Lorelse_done1407, label %Lorelse_right1406
Lorelse_right1406:
  %t44 = load i32, ptr %row_s12599, !range !10
  %t46 = getelementptr i8, ptr %result_s12598, i64 10  ; field
  %t47 = load i32, ptr %t46  ; .Row_Count
  %t48 = icmp sgt i32 %t44, %t47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Lorelse_merge1409
Lorelse_merge1409:
  br label %Lorelse_done1407
Lorelse_done1407:
  %t51 = phi i1 [ true, %Lorelse_check1408 ], [ %t50, %Lorelse_merge1409 ]
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Lorelse_check1412
Lorelse_check1412:
  br i1 %t53, label %Lorelse_done1411, label %Lorelse_right1410
Lorelse_right1410:
  %t54 = load i32, ptr %column_s12600, !range !10
  %t56 = getelementptr i8, ptr %result_s12598, i64 14  ; field
  %t57 = load i32, ptr %t56  ; .Column_Count
  %t58 = icmp sgt i32 %t54, %t57
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br label %Lorelse_merge1413
Lorelse_merge1413:
  br label %Lorelse_done1411
Lorelse_done1411:
  %t61 = phi i1 [ true, %Lorelse_check1412 ], [ %t60, %Lorelse_merge1413 ]
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br label %Lorelse_check1416
Lorelse_check1416:
  br i1 %t63, label %Lorelse_done1415, label %Lorelse_right1414
Lorelse_right1414:
  %t64 = load i64, ptr %index_s12601
  ; apply Long (type conversion)
  %t66 = getelementptr i8, ptr %this_s12597, i64 66  ; field
  %t67 = load i32, ptr %t66  ; .Field_Count
  ; bound check omitted: the operands confine the value to Long
  %t68 = sext i32 %t67 to i64
  %t69 = icmp sgt i64 %t64, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Lorelse_merge1417
Lorelse_merge1417:
  br label %Lorelse_done1415
Lorelse_done1415:
  %t72 = phi i1 [ true, %Lorelse_check1416 ], [ %t71, %Lorelse_merge1417 ]
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L1418, label %L1419  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1418:
  ; [sparrow-postgres.adb:929:10]
  ; RETURN from Field_At
  ; apply Field (type conversion)
  %t76 = load i64, ptr @sparrow__postgres_wire__null_field, align 1  ; the result travels in registers
  ret i64 %t76
L1419:
  br label %L1405
  ; -- END IF
L1405:
  ; [sparrow-postgres.adb:931:7]
  ; RETURN from Field_At
  %t78 = getelementptr i8, ptr %this_s12597, i64 50  ; field
  %t79 = load {ptr, ptr}, ptr %t78  ; .Fields
  %a.data = extractvalue {ptr, ptr} %t79, 0
  %a.bounds = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t86 = icmp eq ptr %a.data, null
  br i1 %t86, label %L1420, label %L1421, !prof !0
L1420:
  br label %L1400  ; access check (null dereference)
L1421:
  ; apply POSITIVE (type conversion)
  %t87 = load i64, ptr %index_s12601
  %t90 = sext i32 1 to i64
  %t91 = sext i32 2147483647 to i64
  %t92 = icmp sge i64 %t87, %t90
  %t93 = icmp sle i64 %t87, %t91
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L1423, label %L1422, !prof !1
L1422:
  br label %L1400  ; bound check
L1423:
  %t95 = trunc i64 %t87 to i32
  %a.last = sext i32 %t95 to i64
  %t97 = sext i32 %a1.first to i64
  %t98 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t97  ; index - first
  %t100 = sub i64 %t98, %t97
  %t101 = add i64 %t100, 1
  %t102 = icmp slt i64 %t101, 1
  %index.room = select i1 %t102, i64 0, i64 %t101  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1424, label %L1425, !prof !0
L1424:
  br label %L1400  ; index check failed
L1425:
  %t105 = sext i32 %t95 to i64
  %t106 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t105, %t106  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [8 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  %t109 = load i64, ptr %a.elt.addr, align 1  ; the result travels in registers
  ret i64 %t109
}


; ============================================================
; FUNCTION Text
  ; [sparrow-postgres.adb:935:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__text_s4031647431(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %t9 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1427, label %L1426, !prof !1  ; stack extent probe
L1426:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1427
L1427:
  %this_s12602 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12603 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:936:16]
  ; RETURN from Text
  ; apply Str_UTF8 (type conversion)
  ; apply Text (function)
  ; apply Data (function)
  %t6 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12602)
  ; apply Wire (function)
  %t8 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12603)
  store i64 %t8, ptr %t9, align 8
  %t10 = call {ptr, ptr} @sparrow__postgres_wire__text_s2695507899({ptr, ptr} %t6, ptr %t9)
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = icmp sle i32 %a1.first, %a1.last
  %t19 = icmp slt i32 %a1.first, 1
  %t20 = icmp sgt i32 %a1.first, 2147483647
  %t21 = or i1 %t19, %t20  ; low bound outside index subtype
  %t22 = icmp slt i32 %a1.last, 1
  %t23 = icmp sgt i32 %a1.last, 2147483647
  %t24 = or i1 %t22, %t23  ; high bound outside index subtype
  %t25 = or i1 %t21, %t24
  %t26 = and i1 %t18, %t25  ; non-null dim bound outside index subtype
  br i1 %t26, label %L1428, label %L1429, !prof !0
L1428:
  br label %L1430
L1430:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; array bound outside target index subtype
  unreachable
L1429:
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t34 = sext i32 %a1.first.31 to i64
  %t35 = sext i32 %a1.last.33 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = mul i64 %t39, 1
  %a.block.bytes = add i64 %t40, 8  ; bounds and elements together
  %a.bounds.42 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.43 = getelementptr i8, ptr %a.bounds.42, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.42, ptr %a.bounds.29, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.43, ptr %a.data, i64 %t40, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.43, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.42, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Bytes
  ; [sparrow-postgres.adb:938:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__bytes_s2699256703(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %t9 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1432, label %L1431, !prof !1  ; stack extent probe
L1431:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1432
L1432:
  %this_s12604 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12605 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:938:87]
  ; RETURN from Bytes
  ; apply Text (function)
  ; apply Data (function)
  %t6 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12604)
  ; apply Wire (function)
  %t8 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12605)
  store i64 %t8, ptr %t9, align 8
  %t10 = call {ptr, ptr} @sparrow__postgres_wire__text_s2695507899({ptr, ptr} %t6, ptr %t9)
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = sext i32 %a1.first to i64
  %t18 = sext i32 %a1.last to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %a.block.bytes = add i64 %t23, 8  ; bounds and elements together
  %a.bounds.25 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.26 = getelementptr i8, ptr %a.bounds.25, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.25, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.26, ptr %a.data, i64 %t23, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.26, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.25, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-postgres.adb:940:4]
; ============================================================
define i64 @sparrow__postgres__integer_value_s4105181870(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t11 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1434, label %L1433, !prof !1  ; stack extent probe
L1433:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1434
L1434:
  %this_s12606 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12607 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:941:35]
  ; RETURN from Integer_Value
  ; apply Integer_Value (function)
  ; apply Data (function)
  %t8 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12606)
  ; apply Wire (function)
  %t10 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12607)
  store i64 %t10, ptr %t11, align 8
  %t12 = call i64 @sparrow__postgres_wire__integer_value_s2901713690({ptr, ptr} %t8, ptr %t11)
  ; bound check omitted: the operands confine the value to Long
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t12
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-postgres.adb:943:4]
; ============================================================
define i8 @sparrow__postgres__boolean_value_s3038736030(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t11 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1436, label %L1435, !prof !1  ; stack extent probe
L1435:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1436
L1436:
  %this_s12608 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12609 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:944:35]
  ; RETURN from Boolean_Value
  ; apply Boolean_Value (function)
  ; apply Data (function)
  %t8 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12608)
  ; apply Wire (function)
  %t10 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12609)
  store i64 %t10, ptr %t11, align 8
  %t12 = call i8 @sparrow__postgres_wire__boolean_value_s4225302770({ptr, ptr} %t8, ptr %t11)
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t12
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-postgres.adb:946:4]
; ============================================================
define double @sparrow__postgres__float_value_s2917884477(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t11 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1438, label %L1437, !prof !1  ; stack extent probe
L1437:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1438
L1438:
  %this_s12610 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12611 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:947:33]
  ; RETURN from Float_Value
  ; apply Float_Value (function)
  ; apply Data (function)
  %t8 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12610)
  ; apply Wire (function)
  %t10 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12611)
  store i64 %t10, ptr %t11, align 8
  %t12 = call double @sparrow__postgres_wire__float_value_s3709857337({ptr, ptr} %t8, ptr %t11)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret double %t12
}


; ============================================================
; FUNCTION Timestamp_Value
  ; [sparrow-postgres.adb:949:4]
; ============================================================
define i64 @sparrow__postgres__timestamp_value_s2257032930(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly dereferenceable(8) %p1) {
entry:
  %value_s12614 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1440, label %L1439, !prof !1  ; stack extent probe
L1439:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1440
L1440:
  %this_s12612 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12613 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres.adb:950:7]
  ; CONST Value : i64
  ; apply Integer_Value (function)
  %t7 = call i64 @sparrow__postgres__integer_value_s4105181870(ptr %this_s12612, ptr %item_s12613)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t7, ptr %value_s12614
  ; [sparrow-postgres.adb:952:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Null (function)
  %t9 = call i8 @sparrow__postgres__is_null_s2207201480(ptr %item_s12613)
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L1442, label %L1443  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1442:
  ; [sparrow-postgres.adb:953:10]
  ; RETURN from Timestamp_Value
  %t11 = add i32 0, 0
  %t12 = sext i32 %t11 to i64
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  ret i64 %t12
L1443:
  br label %L1441
  ; -- END IF
L1441:
  ; [sparrow-postgres.adb:955:7]
  ; RETURN from Timestamp_Value
  ; apply Unix_Microseconds (type conversion)
  ; [sparrow-postgres.adb:955:33]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t13 = load i64, ptr %value_s12614
  %t14 = add i64 0, 9223372036854775807  ; Last'LAST
  %t17 = sub nsw i64 %t14, 946684800000000  ; wrapping here is erroneous or impossible
  %t18 = icmp sgt i64 %t13, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L1445, label %L1446  ; IF expression condition
L1445:
  %t21 = add i64 0, 9223372036854775807  ; Last'LAST
  br label %L1447
L1447:
  br label %L1444
L1446:
  %t22 = load i64, ptr %value_s12614
  %t25 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t22, i64 946684800000000)
  %t26 = extractvalue {i64, i1} %t25, 0
  %t27 = extractvalue {i64, i1} %t25, 1
  br i1 %t27, label %L1448, label %L1449, !prof !0
L1448:
  br label %L1450
L1450:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; arithmetic overflow
  unreachable
L1449:
  br label %L1451
L1451:
  br label %L1444
L1444:
  %t29 = phi i64 [ %t21, %L1447 ], [ %t26, %L1451 ]
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  ret i64 %t29
}


; ============================================================
; FUNCTION Element_Count
  ; [sparrow-postgres.adb:959:4]
; ============================================================
define i32 @sparrow__postgres__element_count_s2312990496(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) inlinehint {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t11 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1453, label %L1452, !prof !1  ; stack extent probe
L1452:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1453
L1453:
  %this_s12615 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12616 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:960:35]
  ; RETURN from Element_Count
  ; apply Element_Count (function)
  ; apply Data (function)
  %t8 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12615)
  ; apply Wire (function)
  %t10 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12616)
  store i64 %t10, ptr %t11, align 8
  %t12 = call i32 @sparrow__postgres_wire__element_count_s3548818068({ptr, ptr} %t8, ptr %t11)
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t12
}


; ============================================================
; FUNCTION Element
  ; [sparrow-postgres.adb:962:4]
; ============================================================
define i64 @sparrow__postgres__element_s2690708530(ptr nonnull readonly nocapture dereferenceable(643) %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1, i32 %p2) inlinehint {
entry:
  %index_s12619 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %t11 = alloca i64, align 8  ; the result came back as a value
  %t14 = alloca i64, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1455, label %L1454, !prof !1  ; stack extent probe
L1454:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1455
L1455:
  %this_s12617 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12618 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %index_s12619
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:963:13]
  ; RETURN from Element
  ; apply Field (type conversion)
  ; apply Element (function)
  ; apply Data (function)
  %t8 = call {ptr, ptr} @sparrow__postgres__data_s3270646737(ptr %this_s12617)
  ; apply Wire (function)
  %t10 = call i64 @sparrow__postgres__wire_s3559285325(ptr %item_s12618)
  store i64 %t10, ptr %t11, align 8
  %t12 = load i32, ptr %index_s12619, !range !10
  %t13 = call i64 @sparrow__postgres_wire__element_s3381496700({ptr, ptr} %t8, ptr %t11, i32 %t12)
  store i64 %t13, ptr %t14, align 8
  %t15 = load i64, ptr %t14, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t15
}

  ; [sparrow-postgres.adb:967:4]
  ; CONST Minimum_Libpq : i32

; ============================================================
; FUNCTION Version_Image
  ; [sparrow-postgres.adb:970:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres__version_image_s3081330594(i32 %p0) inlinehint {
entry:
  %version_s12622 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1457, label %L1456, !prof !1  ; stack extent probe
L1456:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1457
L1457:
  store i32 %p0, ptr %version_s12622
  ; [sparrow-postgres.adb:972:7]
  ; RETURN from Version_Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t5 = load i32, ptr %version_s12622
  %t6 = add i32 0, 10000
  %t7 = sdiv i32 %t5, %t6
  ; bound check omitted: the operands confine the value to Long
  %t8 = sext i32 %t7 to i64
  %t9 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t8)
  %t10 = getelementptr [1 x i8], ptr @.str46, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd61, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t13 = load i32, ptr %version_s12622
  %t14 = add i32 0, 10000
  %t16 = ashr i32 %t13, 31  ; all ones when the dividend is negative
  %t17 = xor i32 %t13, %t16  ; reflect a negative dividend
  %t18 = udiv i32 %t17, 10000
  %t19 = xor i32 %t18, %t16  ; floor quotient
  %t20 = mul i32 %t19, 10000
  %t15 = sub i32 %t13, %t20
  ; bound check omitted: the operands confine the value to Long
  %t21 = sext i32 %t15 to i64
  %t22 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t21)
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %a.data.34 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %a.data.40 = extractvalue {ptr, ptr} %t22, 0
  %t41 = sext i32 %a1.first to i64
  %t42 = sext i32 %a1.last to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %t47 = sext i32 %a1.first.31 to i64
  %t48 = sext i32 %a1.last.33 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = add i64 %t46, %t52
  %t54 = sext i32 %a1.first.37 to i64
  %t55 = sext i32 %a1.last.39 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i64 %t53, %t59
  %t61 = icmp eq i64 %t46, 0
  %t62 = select i1 %t61, i32 %a1.first.31, i32 %a1.first  ; result low (null-left → right's low)
  %t63 = icmp eq i64 %t53, 0
  %t64 = select i1 %t63, i32 %a1.first.37, i32 %t62  ; result low (null-left → right's low)
  %t65 = sext i32 %t64 to i64
  %t66 = add i64 %t65, %t60
  %t67 = sub i64 %t66, 1  ; low + total_len - 1
  %t68 = sext i32 %a1.last.39 to i64
  %t69 = select i1 %t63, i64 %t68, i64 %t67  ; result high (null-left → right's high)
  %t70 = icmp ne i64 %t60, 0
  %t72 = sext i32 2147483647 to i64
  %t73 = icmp sgt i64 %t69, %t72
  %t74 = and i1 %t73, %t70  ; upper-bound check (non-null result)
  br i1 %t74, label %L1458, label %L1459, !prof !0
L1458:
  br label %L1460
L1460:
  %t75 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t75)  ; catenation result upper bound exceeds index subtype
  unreachable
L1459:
  %a.block.bytes = add i64 %t60, 8  ; bounds and elements together
  %a.bounds.77 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.78 = getelementptr i8, ptr %a.bounds.77, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.78, ptr %a.data, i64 %t46, i1 false)
  %t79 = getelementptr i8, ptr %a.data.78, i64 %t46
  call void @llvm.memcpy.p0.p0.i64(ptr %t79, ptr %a.data.34, i64 %t52, i1 false)
  %t80 = add i64 %t46, %t52  ; past operand 2
  %t81 = getelementptr i8, ptr %a.data.78, i64 %t80
  call void @llvm.memcpy.p0.p0.i64(ptr %t81, ptr %a.data.40, i64 %t59, i1 false)
  %t82 = trunc i64 %t69 to i32
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  store i32 %t64, ptr %a1.first.addr.83
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  store i32 %t82, ptr %a1.last.addr.84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %a.data.78, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr %a.bounds.77, 1
  ret {ptr, ptr} %fat.86
}


; Package body elaboration
define void @sparrow__postgres___elab() {
entry:
  %t7 = alloca [1 x i32]  ; array aggregate
  %ss.mark = alloca { ptr, i64, i64 }
  %sparrow__postgres__line_s12623 = alloca {ptr, ptr}
  %t335 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1462, label %L1461, !prof !1  ; stack extent probe
L1461:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1462
L1462:
  ; elaborate No_Parameters
  %t6 = getelementptr i8, ptr @sparrow__postgres__no_parameters, i64 0
  %t8 = add i32 0, 0
  %t11 = icmp uge i32 %t8, 0
  %t12 = icmp ule i32 %t8, 4294967295
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L1464, label %L1463, !prof !1
L1463:
  br label %L1465
L1465:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L1464:
  %t15 = getelementptr i32, ptr %t7, i32 0
  store i32 %t8, ptr %t15
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %t7, i64 0, i1 false)
  ; elaborate No_State
  %t18 = getelementptr i8, ptr @sparrow__postgres__no_state, i64 0
  %t19 = getelementptr [5 x i8], ptr @.str47, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd62, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t25 = sext i32 1 to i64
  %t26 = sext i32 5 to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t46 = sext i32 %a1.first.43 to i64
  %t47 = sext i32 %a1.last.45 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = sext i32 1 to i64
  %t53 = sext i32 5 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = icmp ne i64 %t51, 0
  %t59 = icmp ne i64 %t30, 0
  %t60 = or i1 %t58, %t59
  %t61 = icmp ne i64 %t41, %t57
  %t62 = and i1 %t61, %t60
  br i1 %t62, label %L1466, label %L1467, !prof !0
L1466:
  br label %L1465  ; length check failed
L1467:
  call void @llvm.memmove.p0.p0.i64(ptr %t18, ptr %a.data, i64 5, i1 false)
  ; elaborate Unique_Violation
  %t65 = getelementptr i8, ptr @sparrow__postgres__unique_violation, i64 0
  %t66 = getelementptr [5 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd63, 1
  %a.data.69 = extractvalue {ptr, ptr} %fat.68, 0
  %t72 = sext i32 1 to i64
  %t73 = sext i32 5 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %a.bounds.78 = extractvalue {ptr, ptr} %fat.68, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = sext i32 %a1.first.80 to i64
  %t84 = sext i32 %a1.last.82 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = sext i32 %a1.first.90 to i64
  %t94 = sext i32 %a1.last.92 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %t99 = sext i32 1 to i64
  %t100 = sext i32 5 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %t105 = icmp ne i64 %t98, 0
  %t106 = icmp ne i64 %t77, 0
  %t107 = or i1 %t105, %t106
  %t108 = icmp ne i64 %t88, %t104
  %t109 = and i1 %t108, %t107
  br i1 %t109, label %L1468, label %L1469, !prof !0
L1468:
  br label %L1465  ; length check failed
L1469:
  call void @llvm.memmove.p0.p0.i64(ptr %t65, ptr %a.data.69, i64 5, i1 false)
  ; elaborate Foreign_Key_Violation
  %t112 = getelementptr i8, ptr @sparrow__postgres__foreign_key_violation, i64 0
  %t113 = getelementptr [5 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %t113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr @.bnd64, 1
  %a.data.116 = extractvalue {ptr, ptr} %fat.115, 0
  %t119 = sext i32 1 to i64
  %t120 = sext i32 5 to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %a.bounds.125 = extractvalue {ptr, ptr} %fat.115, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = sext i32 %a1.first.127 to i64
  %t131 = sext i32 %a1.last.129 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t140 = sext i32 %a1.first.137 to i64
  %t141 = sext i32 %a1.last.139 to i64
  %t142 = sub i64 %t141, %t140
  %t143 = add i64 %t142, 1
  %t144 = icmp sgt i64 %t140, %t141
  %t145 = select i1 %t144, i64 0, i64 %t143
  %t146 = sext i32 1 to i64
  %t147 = sext i32 5 to i64
  %t148 = sub i64 %t147, %t146
  %t149 = add i64 %t148, 1
  %t150 = icmp sgt i64 %t146, %t147
  %t151 = select i1 %t150, i64 0, i64 %t149
  %t152 = icmp ne i64 %t145, 0
  %t153 = icmp ne i64 %t124, 0
  %t154 = or i1 %t152, %t153
  %t155 = icmp ne i64 %t135, %t151
  %t156 = and i1 %t155, %t154
  br i1 %t156, label %L1470, label %L1471, !prof !0
L1470:
  br label %L1465  ; length check failed
L1471:
  call void @llvm.memmove.p0.p0.i64(ptr %t112, ptr %a.data.116, i64 5, i1 false)
  ; elaborate Not_Null_Violation
  %t159 = getelementptr i8, ptr @sparrow__postgres__not_null_violation, i64 0
  %t160 = getelementptr [5 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.161 = insertvalue {ptr, ptr} undef, ptr %t160, 0
  %fat.162 = insertvalue {ptr, ptr} %fat.data.161, ptr @.bnd65, 1
  %a.data.163 = extractvalue {ptr, ptr} %fat.162, 0
  %t166 = sext i32 1 to i64
  %t167 = sext i32 5 to i64
  %t168 = sub i64 %t167, %t166
  %t169 = add i64 %t168, 1
  %t170 = icmp sgt i64 %t166, %t167
  %t171 = select i1 %t170, i64 0, i64 %t169
  %a.bounds.172 = extractvalue {ptr, ptr} %fat.162, 1
  %a1.first.addr.173 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  %a1.first.174 = load i32, ptr %a1.first.addr.173
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  %a1.last.176 = load i32, ptr %a1.last.addr.175
  %t177 = sext i32 %a1.first.174 to i64
  %t178 = sext i32 %a1.last.176 to i64
  %t179 = sub i64 %t178, %t177
  %t180 = add i64 %t179, 1
  %t181 = icmp sgt i64 %t177, %t178
  %t182 = select i1 %t181, i64 0, i64 %t180
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  %t187 = sext i32 %a1.first.184 to i64
  %t188 = sext i32 %a1.last.186 to i64
  %t189 = sub i64 %t188, %t187
  %t190 = add i64 %t189, 1
  %t191 = icmp sgt i64 %t187, %t188
  %t192 = select i1 %t191, i64 0, i64 %t190
  %t193 = sext i32 1 to i64
  %t194 = sext i32 5 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %t199 = icmp ne i64 %t192, 0
  %t200 = icmp ne i64 %t171, 0
  %t201 = or i1 %t199, %t200
  %t202 = icmp ne i64 %t182, %t198
  %t203 = and i1 %t202, %t201
  br i1 %t203, label %L1472, label %L1473, !prof !0
L1472:
  br label %L1465  ; length check failed
L1473:
  call void @llvm.memmove.p0.p0.i64(ptr %t159, ptr %a.data.163, i64 5, i1 false)
  ; elaborate Check_Violation
  %t206 = getelementptr i8, ptr @sparrow__postgres__check_violation, i64 0
  %t207 = getelementptr [5 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.208 = insertvalue {ptr, ptr} undef, ptr %t207, 0
  %fat.209 = insertvalue {ptr, ptr} %fat.data.208, ptr @.bnd66, 1
  %a.data.210 = extractvalue {ptr, ptr} %fat.209, 0
  %t213 = sext i32 1 to i64
  %t214 = sext i32 5 to i64
  %t215 = sub i64 %t214, %t213
  %t216 = add i64 %t215, 1
  %t217 = icmp sgt i64 %t213, %t214
  %t218 = select i1 %t217, i64 0, i64 %t216
  %a.bounds.219 = extractvalue {ptr, ptr} %fat.209, 1
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.221 = load i32, ptr %a1.first.addr.220
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %t224 = sext i32 %a1.first.221 to i64
  %t225 = sext i32 %a1.last.223 to i64
  %t226 = sub i64 %t225, %t224
  %t227 = add i64 %t226, 1
  %t228 = icmp sgt i64 %t224, %t225
  %t229 = select i1 %t228, i64 0, i64 %t227
  %a1.first.addr.230 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.231 = load i32, ptr %a1.first.addr.230
  %a1.last.addr.232 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.233 = load i32, ptr %a1.last.addr.232
  %t234 = sext i32 %a1.first.231 to i64
  %t235 = sext i32 %a1.last.233 to i64
  %t236 = sub i64 %t235, %t234
  %t237 = add i64 %t236, 1
  %t238 = icmp sgt i64 %t234, %t235
  %t239 = select i1 %t238, i64 0, i64 %t237
  %t240 = sext i32 1 to i64
  %t241 = sext i32 5 to i64
  %t242 = sub i64 %t241, %t240
  %t243 = add i64 %t242, 1
  %t244 = icmp sgt i64 %t240, %t241
  %t245 = select i1 %t244, i64 0, i64 %t243
  %t246 = icmp ne i64 %t239, 0
  %t247 = icmp ne i64 %t218, 0
  %t248 = or i1 %t246, %t247
  %t249 = icmp ne i64 %t229, %t245
  %t250 = and i1 %t249, %t248
  br i1 %t250, label %L1474, label %L1475, !prof !0
L1474:
  br label %L1465  ; length check failed
L1475:
  call void @llvm.memmove.p0.p0.i64(ptr %t206, ptr %a.data.210, i64 5, i1 false)
  ; elaborate Serialization_Failure
  %t253 = getelementptr i8, ptr @sparrow__postgres__serialization_failure, i64 0
  %t254 = getelementptr [5 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.255 = insertvalue {ptr, ptr} undef, ptr %t254, 0
  %fat.256 = insertvalue {ptr, ptr} %fat.data.255, ptr @.bnd67, 1
  %a.data.257 = extractvalue {ptr, ptr} %fat.256, 0
  %t260 = sext i32 1 to i64
  %t261 = sext i32 5 to i64
  %t262 = sub i64 %t261, %t260
  %t263 = add i64 %t262, 1
  %t264 = icmp sgt i64 %t260, %t261
  %t265 = select i1 %t264, i64 0, i64 %t263
  %a.bounds.266 = extractvalue {ptr, ptr} %fat.256, 1
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.268 = load i32, ptr %a1.first.addr.267
  %a1.last.addr.269 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.270 = load i32, ptr %a1.last.addr.269
  %t271 = sext i32 %a1.first.268 to i64
  %t272 = sext i32 %a1.last.270 to i64
  %t273 = sub i64 %t272, %t271
  %t274 = add i64 %t273, 1
  %t275 = icmp sgt i64 %t271, %t272
  %t276 = select i1 %t275, i64 0, i64 %t274
  %a1.first.addr.277 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.278 = load i32, ptr %a1.first.addr.277
  %a1.last.addr.279 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.280 = load i32, ptr %a1.last.addr.279
  %t281 = sext i32 %a1.first.278 to i64
  %t282 = sext i32 %a1.last.280 to i64
  %t283 = sub i64 %t282, %t281
  %t284 = add i64 %t283, 1
  %t285 = icmp sgt i64 %t281, %t282
  %t286 = select i1 %t285, i64 0, i64 %t284
  %t287 = sext i32 1 to i64
  %t288 = sext i32 5 to i64
  %t289 = sub i64 %t288, %t287
  %t290 = add i64 %t289, 1
  %t291 = icmp sgt i64 %t287, %t288
  %t292 = select i1 %t291, i64 0, i64 %t290
  %t293 = icmp ne i64 %t286, 0
  %t294 = icmp ne i64 %t265, 0
  %t295 = or i1 %t293, %t294
  %t296 = icmp ne i64 %t276, %t292
  %t297 = and i1 %t296, %t295
  br i1 %t297, label %L1476, label %L1477, !prof !0
L1476:
  br label %L1465  ; length check failed
L1477:
  call void @llvm.memmove.p0.p0.i64(ptr %t253, ptr %a.data.257, i64 5, i1 false)
  store i1 true, ptr @sparrow__postgres__is_null_s2207201480.elab  ; Is_Null body elaborated
  store i1 true, ptr @sparrow__postgres__is_connected_s2166706520.elab  ; Is_Connected body elaborated
  ; elaborate Execute_Command
  %t299 = add i8 0, 69
  store i8 %t299, ptr @sparrow__postgres__execute_command
  ; elaborate Sync_Command
  %t300 = add i8 0, 83
  store i8 %t300, ptr @sparrow__postgres__sync_command
  store i1 true, ptr @sparrow__postgres__connect_s2398935535.elab  ; Connect body elaborated
  store i1 true, ptr @sparrow__postgres__disconnect_s2757904373.elab  ; Disconnect body elaborated
  store i1 true, ptr @sparrow__postgres__prepare_s2780895088.elab  ; Prepare body elaborated
  store i1 true, ptr @sparrow__postgres__prepare_s3636318809.elab  ; Prepare body elaborated
  store i1 true, ptr @sparrow__postgres__run_script_s4263024952.elab  ; Run_Script body elaborated
  store i1 true, ptr @sparrow__postgres__bind_s2780895088.elab  ; Bind body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s2259749591.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_bytes_s2398935535.elab  ; Add_Bytes body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s2155834782.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s2420718606.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_parameter_s4004566477.elab  ; Add_Parameter body elaborated
  store i1 true, ptr @sparrow__postgres__add_timestamp_s3285856434.elab  ; Add_Timestamp body elaborated
  store i1 true, ptr @sparrow__postgres__add_null_s2757904373.elab  ; Add_Null body elaborated
  store i1 true, ptr @sparrow__postgres__begin_array_s2430196439.elab  ; Begin_Array body elaborated
  store i1 true, ptr @sparrow__postgres__add_element_s2259749591.elab  ; Add_Element body elaborated
  store i1 true, ptr @sparrow__postgres__add_element_s2155834782.elab  ; Add_Element body elaborated
  store i1 true, ptr @sparrow__postgres__end_array_s2757904373.elab  ; End_Array body elaborated
  store i1 true, ptr @sparrow__postgres__execute_s2757904373.elab  ; Execute body elaborated
  store i1 true, ptr @sparrow__postgres__sync_s2757904373.elab  ; Sync body elaborated
  store i1 true, ptr @sparrow__postgres__discard_unsent_s2757904373.elab  ; Discard_Unsent body elaborated
  store i1 true, ptr @sparrow__postgres__flush_s2757904373.elab  ; Flush body elaborated
  store i1 true, ptr @sparrow__postgres__take_rows_s2252769884.elab  ; Take_Rows body elaborated
  store i1 true, ptr @sparrow__postgres__read_results_s2329365893.elab  ; Read_Results body elaborated
  store i1 true, ptr @sparrow__postgres__fetch_s3370847276.elab  ; Fetch body elaborated
  store i1 true, ptr @sparrow__postgres__try_flush_s2420718606.elab  ; Try_Flush body elaborated
  store i1 true, ptr @sparrow__postgres__try_read_results_s2409671110.elab  ; Try_Read_Results body elaborated
  store i1 true, ptr @sparrow__postgres__last_failure_s3270646737.elab  ; Last_Failure body elaborated
  store i1 true, ptr @sparrow__postgres__column_of_s2675760035.elab  ; Column_Of body elaborated
  store i1 true, ptr @sparrow__postgres__column_name_s3643099979.elab  ; Column_Name body elaborated
  store i1 true, ptr @sparrow__postgres__column_type_s2821901784.elab  ; Column_Type body elaborated
  store i1 true, ptr @sparrow__postgres__field_at_s2300245703.elab  ; Field_At body elaborated
  store i1 true, ptr @sparrow__postgres__field_at_s2571443234.elab  ; Field_At body elaborated
  store i1 true, ptr @sparrow__postgres__text_s4031647431.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__postgres__bytes_s2699256703.elab  ; Bytes body elaborated
  store i1 true, ptr @sparrow__postgres__integer_value_s4105181870.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__postgres__boolean_value_s3038736030.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__postgres__float_value_s2917884477.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__postgres__timestamp_value_s2257032930.elab  ; Timestamp_Value body elaborated
  store i1 true, ptr @sparrow__postgres__element_count_s2312990496.elab  ; Element_Count body elaborated
  store i1 true, ptr @sparrow__postgres__element_s2690708530.elab  ; Element body elaborated
  ; [sparrow-postgres.adb:975:4]
  ; IF statement
  ; -- evaluate condition
  %t301 = call i32 @sparrow__postgres__pqlibversion_s3548187960()
  %t303 = icmp slt i32 %t301, 160000
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L1479, label %L1480  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1479:
  ; [sparrow-postgres.adb:976:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-postgres.adb:977:10]
  ; CONST Line : {ptr, ptr}
  %t308 = getelementptr [72 x i8], ptr @.str53, i64 0, i64 0
  %fat.data.309 = insertvalue {ptr, ptr} undef, ptr %t308, 0
  %fat.310 = insertvalue {ptr, ptr} %fat.data.309, ptr @.bnd68, 1
  ; apply Version_Image (function)
  %t311 = call i32 @sparrow__postgres__pqlibversion_s3548187960()
  %t312 = call {ptr, ptr} @sparrow__postgres__version_image_s3081330594(i32 %t311)
  %t313 = getelementptr [88 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.314 = insertvalue {ptr, ptr} undef, ptr %t313, 0
  %fat.315 = insertvalue {ptr, ptr} %fat.data.314, ptr @.bnd69, 1
  %a.bounds.317 = extractvalue {ptr, ptr} %fat.310, 1
  %a1.first.addr.318 = getelementptr inbounds i32, ptr %a.bounds.317, i32 0
  %a1.first.319 = load i32, ptr %a1.first.addr.318
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.317, i32 1
  %a1.last.321 = load i32, ptr %a1.last.addr.320
  %a.data.322 = extractvalue {ptr, ptr} %fat.310, 0
  %a.bounds.323 = extractvalue {ptr, ptr} %t312, 1
  %a1.first.addr.324 = getelementptr inbounds i32, ptr %a.bounds.323, i32 0
  %a1.first.325 = load i32, ptr %a1.first.addr.324
  %a1.last.addr.326 = getelementptr inbounds i32, ptr %a.bounds.323, i32 1
  %a1.last.327 = load i32, ptr %a1.last.addr.326
  %a.data.328 = extractvalue {ptr, ptr} %t312, 0
  %a.bounds.329 = extractvalue {ptr, ptr} %fat.315, 1
  %a1.first.addr.330 = getelementptr inbounds i32, ptr %a.bounds.329, i32 0
  %a1.first.331 = load i32, ptr %a1.first.addr.330
  %a1.last.addr.332 = getelementptr inbounds i32, ptr %a.bounds.329, i32 1
  %a1.last.333 = load i32, ptr %a1.last.addr.332
  %a.data.334 = extractvalue {ptr, ptr} %fat.315, 0
  store i8 10, ptr %t335
  %fat.data.336 = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat.337 = insertvalue {ptr, ptr} %fat.data.336, ptr @.bnd70, 1
  %a.bounds.338 = extractvalue {ptr, ptr} %fat.337, 1
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 0
  %a1.first.340 = load i32, ptr %a1.first.addr.339
  %a1.last.addr.341 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.342 = load i32, ptr %a1.last.addr.341
  %a.data.343 = extractvalue {ptr, ptr} %fat.337, 0
  %t344 = sext i32 %a1.first.319 to i64
  %t345 = sext i32 %a1.last.321 to i64
  %t346 = sub i64 %t345, %t344
  %t347 = add i64 %t346, 1
  %t348 = icmp sgt i64 %t344, %t345
  %t349 = select i1 %t348, i64 0, i64 %t347
  %t350 = sext i32 %a1.first.325 to i64
  %t351 = sext i32 %a1.last.327 to i64
  %t352 = sub i64 %t351, %t350
  %t353 = add i64 %t352, 1
  %t354 = icmp sgt i64 %t350, %t351
  %t355 = select i1 %t354, i64 0, i64 %t353
  %t356 = add i64 %t349, %t355
  %t357 = sext i32 %a1.first.331 to i64
  %t358 = sext i32 %a1.last.333 to i64
  %t359 = sub i64 %t358, %t357
  %t360 = add i64 %t359, 1
  %t361 = icmp sgt i64 %t357, %t358
  %t362 = select i1 %t361, i64 0, i64 %t360
  %t363 = add i64 %t356, %t362
  %t364 = sext i32 %a1.first.340 to i64
  %t365 = sext i32 %a1.last.342 to i64
  %t366 = sub i64 %t365, %t364
  %t367 = add i64 %t366, 1
  %t368 = icmp sgt i64 %t364, %t365
  %t369 = select i1 %t368, i64 0, i64 %t367
  %t370 = add i64 %t363, %t369
  %t371 = icmp eq i64 %t349, 0
  %t372 = select i1 %t371, i32 %a1.first.325, i32 %a1.first.319  ; result low (null-left → right's low)
  %t373 = icmp eq i64 %t356, 0
  %t374 = select i1 %t373, i32 %a1.first.331, i32 %t372  ; result low (null-left → right's low)
  %t375 = icmp eq i64 %t363, 0
  %t376 = select i1 %t375, i32 %a1.first.340, i32 %t374  ; result low (null-left → right's low)
  %t377 = sext i32 %t376 to i64
  %t378 = add i64 %t377, %t370
  %t379 = sub i64 %t378, 1  ; low + total_len - 1
  %t380 = sext i32 %a1.last.342 to i64
  %t381 = select i1 %t375, i64 %t380, i64 %t379  ; result high (null-left → right's high)
  %t382 = icmp ne i64 %t370, 0
  %t384 = sext i32 2147483647 to i64
  %t385 = icmp sgt i64 %t381, %t384
  %t386 = and i1 %t385, %t382  ; upper-bound check (non-null result)
  br i1 %t386, label %L1481, label %L1482, !prof !0
L1481:
  br label %L1465  ; catenation result upper bound exceeds index subtype
L1482:
  %a.block.bytes = add i64 %t370, 8  ; bounds and elements together
  %stack.now.388 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.389 = ptrtoint ptr %stack.now.388 to i64
  %frame.reaches = sub i64 %stack.now.addr.389, %a.block.bytes  ; where this frame reaches
  %stack.floor.391 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.392 = icmp ugt i64 %frame.reaches, %stack.floor.391
  br i1 %stack.fits.392, label %L1484, label %L1483, !prof !1  ; stack extent probe
L1483:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L1484
L1484:
  %t393 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t393)
  %a.data.394 = getelementptr i8, ptr %t393, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.394, ptr %a.data.322, i64 %t349, i1 false)
  %t395 = getelementptr i8, ptr %a.data.394, i64 %t349
  call void @llvm.memcpy.p0.p0.i64(ptr %t395, ptr %a.data.328, i64 %t355, i1 false)
  %t396 = add i64 %t349, %t355  ; past operand 2
  %t397 = getelementptr i8, ptr %a.data.394, i64 %t396
  call void @llvm.memcpy.p0.p0.i64(ptr %t397, ptr %a.data.334, i64 %t362, i1 false)
  %t398 = add i64 %t396, %t362  ; past operand 3
  %t399 = getelementptr i8, ptr %a.data.394, i64 %t398
  call void @llvm.memcpy.p0.p0.i64(ptr %t399, ptr %a.data.343, i64 %t369, i1 false)
  %t400 = trunc i64 %t381 to i32
  %a1.first.addr.401 = getelementptr inbounds i32, ptr %t393, i32 0
  store i32 %t376, ptr %a1.first.addr.401
  %a1.last.addr.402 = getelementptr inbounds i32, ptr %t393, i32 1
  store i32 %t400, ptr %a1.last.addr.402
  %fat.data.403 = insertvalue {ptr, ptr} undef, ptr %a.data.394, 0
  %fat.404 = insertvalue {ptr, ptr} %fat.data.403, ptr %t393, 1
  store {ptr, ptr} %fat.404, ptr %sparrow__postgres__line_s12623  ; the object IS the result
  ; [sparrow-postgres.adb:982:10]
  ; CALL Write_Error
  ; apply Write_Error (procedure)
  %t405 = load {ptr, ptr}, ptr %sparrow__postgres__line_s12623
  call void @sparrow__os__write_error_s2428157781({ptr, ptr} %t405)
  ; [sparrow-postgres.adb:983:10]
  ; CALL Quit
  ; apply Quit (procedure)
  %t406 = add i32 0, 1
  call void @sparrow__os__quit_s2701081346(i32 %t406)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L1478
L1480:
  br label %L1478
  ; -- END IF
L1478:
  store i1 true, ptr @sparrow__postgres.elab  ; Postgres body elaborated
  ret void
}


; String constants
@sparrow__postgres.elab = linkonce_odr global i1 false
@sparrow__postgres__define_s3540504727.elab = linkonce_odr global i1 false
@sparrow__postgres__connect_s2398935535.elab = linkonce_odr global i1 false
@sparrow__postgres__disconnect_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__is_connected_s2166706520.elab = linkonce_odr global i1 false
@sparrow__postgres__prepare_s2780895088.elab = linkonce_odr global i1 false
@sparrow__postgres__prepare_s3636318809.elab = linkonce_odr global i1 false
@sparrow__postgres__run_script_s4263024952.elab = linkonce_odr global i1 false
@sparrow__postgres__bind_s2780895088.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s2259749591.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s2155834782.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s2420718606.elab = linkonce_odr global i1 false
@sparrow__postgres__add_parameter_s4004566477.elab = linkonce_odr global i1 false
@sparrow__postgres__add_bytes_s2398935535.elab = linkonce_odr global i1 false
@sparrow__postgres__add_timestamp_s3285856434.elab = linkonce_odr global i1 false
@sparrow__postgres__add_null_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__begin_array_s2430196439.elab = linkonce_odr global i1 false
@sparrow__postgres__add_element_s2259749591.elab = linkonce_odr global i1 false
@sparrow__postgres__add_element_s2155834782.elab = linkonce_odr global i1 false
@sparrow__postgres__end_array_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__execute_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__sync_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__flush_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__discard_unsent_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__read_results_s2329365893.elab = linkonce_odr global i1 false
@sparrow__postgres__fetch_s3370847276.elab = linkonce_odr global i1 false
@sparrow__postgres__try_flush_s2420718606.elab = linkonce_odr global i1 false
@sparrow__postgres__try_read_results_s2409671110.elab = linkonce_odr global i1 false
@sparrow__postgres__last_failure_s3270646737.elab = linkonce_odr global i1 false
@sparrow__postgres__field_at_s2571443234.elab = linkonce_odr global i1 false
@sparrow__postgres__column_of_s2675760035.elab = linkonce_odr global i1 false
@sparrow__postgres__column_name_s3643099979.elab = linkonce_odr global i1 false
@sparrow__postgres__column_type_s2821901784.elab = linkonce_odr global i1 false
@sparrow__postgres__field_at_s2300245703.elab = linkonce_odr global i1 false
@sparrow__postgres__is_null_s2207201480.elab = linkonce_odr global i1 false
@sparrow__postgres__text_s4031647431.elab = linkonce_odr global i1 false
@sparrow__postgres__bytes_s2699256703.elab = linkonce_odr global i1 false
@sparrow__postgres__integer_value_s4105181870.elab = linkonce_odr global i1 false
@sparrow__postgres__boolean_value_s3038736030.elab = linkonce_odr global i1 false
@sparrow__postgres__float_value_s2917884477.elab = linkonce_odr global i1 false
@sparrow__postgres__timestamp_value_s2257032930.elab = linkonce_odr global i1 false
@sparrow__postgres__element_count_s2312990496.elab = linkonce_odr global i1 false
@sparrow__postgres__element_s2690708530.elab = linkonce_odr global i1 false
@sparrow__postgres__valid_s2166706520.elab = linkonce_odr global i1 false
@sparrow__postgres__to_ada_s3378204429.elab = linkonce_odr global i1 false
@sparrow__postgres__clip_s2511072277.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [3 x i8] c"...", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@sparrow__postgres__trimmed_s2511072277.elab = linkonce_odr global i1 false
@sparrow__postgres__remember_s2398935535.elab = linkonce_odr global i1 false
@sparrow__postgres__fail_s2398935535.elab = linkonce_odr global i1 false
@sparrow__postgres__fail_from_library_s2398935535.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__postgres__has_nul_s3862502820.elab = linkonce_odr global i1 false
@sparrow__postgres__wants_system_roots_s3862502820.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [7 x i8] c"sslmode", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [11 x i8] c"verify-full", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [11 x i8] c"sslrootcert", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [16 x i8] c"application_name", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [7 x i8] c"sparrow", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [12 x i8] c"require_auth", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [14 x i8] c"!password,!md5", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [11 x i8] c"sslrootcert", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [6 x i8] c"system", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [6 x i8] c"dbname", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [15 x i8] c"client_encoding", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [4 x i8] c"UTF8", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [30 x i8] c"the connection URL holds a NUL", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [37 x i8] c"libpq could not allocate a connection", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 37]  ; static bounds for 1 dims
@__ada_pool.sparrow__postgres__field_array_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__postgres__field_array_access
@__ada_pool.sparrow__postgres__type_oid_array_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__postgres__type_oid_array_access
@sparrow__postgres__require_connection_s2757904373.elab = linkonce_odr global i1 false
@.str18 = private unnamed_addr constant [13 x i8] c"not connected", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@sparrow__postgres__affected_s3478564698.elab = linkonce_odr global i1 false
@sparrow__postgres__describe_s2252769884.elab = linkonce_odr global i1 false
@sparrow__postgres__check_prepared_s3058311039.elab = linkonce_odr global i1 false
@.str19 = private unnamed_addr constant [8 x i8] c"prepare ", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [8 x i8] c"prepare ", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [10 x i8] c"statement ", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [12 x i8] c" holds a NUL", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [9 x i8] c"describe ", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [10 x i8] c"statement ", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [24 x i8] c" has too many parameters", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [28 x i8] c"too many statements prepared", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@sparrow__postgres__described_types_s3480300790.elab = linkonce_odr global i1 false
@word_s12450.elab = linkonce_odr global i1 false
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__postgres__take_rows_s2252769884.elab = linkonce_odr global i1 false
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [22 x i8] c"the script holds a NUL", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [10 x i8] c"run script", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@sparrow__postgres__unsendable_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__next_type_s3867699958.elab = linkonce_odr global i1 false
@sparrow__postgres__added_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__append_integer_value_s3163452271.elab = linkonce_odr global i1 false
@sparrow__postgres__element_added_s2757904373.elab = linkonce_odr global i1 false
@sparrow__postgres__send_execute_s3927641191.elab = linkonce_odr global i1 false
@.str30 = private unnamed_addr constant [4 x i8] c"send", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [89 x i8] c"a statement in the pipeline could not be built (parameters not matching it, or too large)", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 89]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [13 x i8] c"pipeline mode", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [18 x i8] c"malformed pipeline", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [4 x i8] c"sync", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [18 x i8] c"malformed pipeline", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [4 x i8] c"send", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__postgres__add_field_s2909021430.elab = linkonce_odr global i1 false
@.str37 = private unnamed_addr constant [32 x i8] c"the results do not fit in memory", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [30 x i8] c"too many fields in the results", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [32 x i8] c"the results do not fit in memory", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [30 x i8] c"too many fields in the results", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [32 x i8] c"the results do not fit in memory", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [30 x i8] c"too many fields in the results", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [55 x i8] c"no results pending (Flush a group closed by Sync first)", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 55]  ; static bounds for 1 dims
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__postgres__data_s3270646737.elab = linkonce_odr global i1 false
@.str44 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__postgres__wire_s3559285325.elab = linkonce_odr global i1 false
@.str45 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__postgres__version_image_s3081330594.elab = linkonce_odr global i1 false
@.str46 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [5 x i8] c"     ", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [5 x i8] c"23505", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [5 x i8] c"23503", align 2
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [5 x i8] c"23502", align 2
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [5 x i8] c"23514", align 2
@.bnd66 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [5 x i8] c"40001", align 2
@.bnd67 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [72 x i8] c"sparrow: Sparrow needs libpq 16 or later, and this program loaded libpq ", align 2
@.bnd68 = private unnamed_addr constant [2 x i32] [i32 1, i32 72]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [88 x i8] c". Install or update the system's PostgreSQL client library (libpq), then start it again.", align 2
@.bnd69 = private unnamed_addr constant [2 x i32] [i32 1, i32 88]  ; static bounds for 1 dims
@.bnd70 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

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
@interfaces__c__nul = linkonce_odr global i8 0, align 4

; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:133:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:134:3]
; ============================================================
; FUNCTION Is_Nul_Terminated
  ; [turboada-runtime-legacy.ada:137:3]
; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:146:3]
; ============================================================
; FUNCTION Text_Length
  ; [turboada-runtime-legacy.ada:171:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:183:3]
; ============================================================
; PROCEDURE To_C
  ; [turboada-runtime-legacy.ada:191:3]
; ============================================================
; PROCEDURE To_Ada
  ; [turboada-runtime-legacy.ada:208:3]
; Package body elaboration
define linkonce_odr void @interfaces__c___elab() nounwind uwtable {
entry:
  ; elaborate nul
  %t5 = add i8 0, 0  ; First'FIRST
  store i8 %t5, ptr @interfaces__c__nul
  store i1 true, ptr @interfaces__c__to_c_s3694076133.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s3380838621.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__is_nul_terminated_s3399445180.elab  ; Is_Nul_Terminated body elaborated
  store i1 true, ptr @interfaces__c__to_c_s4199585234.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2966292888.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__to_c_s2947667258.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2233878263.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c.elab  ; C body elaborated
  ret void
}


; String constants
@interfaces__c.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s3694076133.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s3380838621.elab = linkonce_odr global i1 false
@interfaces__c__is_nul_terminated_s3399445180.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s4199585234.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2966292888.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s2947667258.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2233878263.elab = linkonce_odr global i1 false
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
  br i1 %stack.fits, label %L2185, label %L2184, !prof !1  ; stack extent probe
L2184:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2185
L2185:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L2187, label %L2186, !prof !1
L2186:
  br label %L2188
L2188:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L2187:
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
declare i8 @sparrow__postgres_wire__is_null_s2489831448(ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i8 @sparrow__buffers__valid_s2718500060(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull dereferenceable(21), i16)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull dereferenceable(21), i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull dereferenceable(21), i32, i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__postgres_wire__short_s2920819091({ptr, ptr}, i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr}, i32)  ; SEPARATE-boundary callee
@sparrow__postgres_wire__null_field = external global [8 x i8]  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__postgres_wire__text_s2695507899({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i64 @sparrow__postgres_wire__integer_value_s2901713690({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i8 @sparrow__postgres_wire__boolean_value_s4225302770({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare double @sparrow__postgres_wire__float_value_s3709857337({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i32 @sparrow__postgres_wire__element_count_s3548818068({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i64 @sparrow__postgres_wire__element_s3381496700({ptr, ptr}, ptr nonnull readonly dereferenceable(8), i32)  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i32 0, i32 65536}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i8 0, i8 -128}
!12 = !{i8 0, i8 3}
