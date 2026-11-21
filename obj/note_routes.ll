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
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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
; ---- Storage: the general heap, the collection pools, the stack probe,
;      the secondary stack ----
; new returns fresh storage, so it aliases nothing the caller holds.
; This is the storage that belongs to no collection -- the bounds of a
; library-level unconstrained array, and the allocator of a pooled
; collection whose created subtype outgrew the block -- so the only
; exhaustion it can report is the operating system's refusal.  A
; collection's own reservation is @__ada_collection_spare, and a
; collection sized by RM 13.2 'STORAGE_SIZE is counted object by object
; by its own @__rt_sscap global.
define linkonce_odr noalias ptr @__ada_allocate(i64 %size) uwtable {
entry:
  %p = call ptr @malloc (i64 %size)
  %isnull = icmp eq ptr %p, null
  br i1 %isnull, label %exhausted, label %ok
ok:
  ret ptr %p
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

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
@.detail.message_null_occurrence = linkonce_odr constant [66 x i8] c"Exception_Message was given an occurrence that holds no exception\00", align 2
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

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__client__request_error = linkonce_odr constant [29 x i8] c"SPARROW.CLIENT.REQUEST_ERROR\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__postgres__connection_error = linkonce_odr constant [34 x i8] c"SPARROW.POSTGRES.CONNECTION_ERROR\00"
@__exc.sparrow__postgres__migrations__migration_error = linkonce_odr constant [44 x i8] c"SPARROW.POSTGRES.MIGRATIONS.MIGRATION_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
declare double @sparrow__floor_s2973613743(double)
declare double @sparrow__ceiling_s2973613743(double)
declare double @sparrow__truncation_s2973613743(double)
@sparrow__version = external global {ptr, ptr}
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
declare i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_header_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_content_type_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__body_streamed_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_nodes_s2351373030(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_text_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__parse_json_s2794339464(ptr nonnull readonly dereferenceable(1651), ptr nonnull, ptr nonnull readonly dereferenceable(1))
declare {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_query_value_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__cookie_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__parameter_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare i64 @sparrow__http__requests__integer_query_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare ptr @sparrow__http__requests__context_s4248556584(ptr nonnull readonly dereferenceable(1651))
declare i16 @sparrow__http__requests__worker_s3755308694(ptr nonnull readonly dereferenceable(1651))
declare i64 @sparrow__http__requests__now_s2724145426(ptr nonnull readonly dereferenceable(1651))
declare i128 @sparrow__http__requests__connection_s3804695972(ptr nonnull readonly dereferenceable(1651))
declare ptr @sparrow__http__requests__trace_s2548968521(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__client_address_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__set_context_s2828936454(ptr nonnull dereferenceable(1651), ptr nonnull readonly dereferenceable(159))
declare void @sparrow__http__requests__load_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__load_head_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__set_client_address_s4140445691(ptr nonnull dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__requests__set_streamed_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__requests__add_parameter_s3052421905(ptr nonnull dereferenceable(1651), {ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i32 @sparrow__http__requests__path_first_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__is_empty_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__free_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__responses__set_header_s3016099915(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__set_content_type_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr nonnull readonly dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__remove_header_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__set_cookie_s2218535062(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr}, i32, {ptr, ptr}, i8, i8, i8)
declare void @sparrow__http__responses__send_s3223637838(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__begin_content_s3038229358(ptr nonnull dereferenceable(51), i16, {ptr, ptr})
declare void @sparrow__http__responses__begin_stream_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__send_bytes_s2501522866(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__fail_s3285478788(ptr nonnull dereferenceable(51), i16)
declare void @sparrow__http__responses__redirect_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__clear_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__free_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__write_head_s4104401671(ptr nonnull readonly dereferenceable(51), ptr nonnull dereferenceable(21), i64, i8)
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
@sparrow__json__no_node = external global i32
@sparrow__json__root = external global i32
@sparrow__json__default_options = external global ptr
declare void @sparrow__json__parse_s2921517333(ptr nonnull, {ptr, ptr}, ptr nonnull dereferenceable(1), ptr nonnull readonly dereferenceable(1))
declare i8 @sparrow__json__is_valid_s2705485922(ptr nonnull readonly)
declare i8 @sparrow__json__kind_of_s2843593631(ptr nonnull readonly, i32)
declare i32 @sparrow__json__member_s4135874505(ptr nonnull readonly, i32, {ptr, ptr})
declare i32 @sparrow__json__first_child_s3434965801(ptr nonnull readonly, i32)
declare i32 @sparrow__json__next_sibling_s3434965801(ptr nonnull readonly, i32)
declare i32 @sparrow__json__child_count_s2242993069(ptr nonnull readonly, i32)
declare {ptr, ptr} @sparrow__json__name_s3969430348(ptr nonnull readonly, i32)
declare {ptr, ptr} @sparrow__json__value_s3969430348(ptr nonnull readonly, i32)
declare i8 @sparrow__json__boolean_value_s3676453575(ptr nonnull readonly, i32)
declare void @sparrow__json__get_integer_s2198352556(ptr nonnull readonly, i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare void @sparrow__json__get_float_s3279158819(ptr nonnull readonly, i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i32 @sparrow__json__find_s2785186249(ptr nonnull readonly, {ptr, ptr}, i32)
declare i32 @sparrow__json__element_s3866508850(ptr nonnull readonly, i32, i32)
declare {ptr, ptr} @sparrow__json__text_s4063376488(ptr nonnull readonly, {ptr, ptr}, {ptr, ptr}, i32)
declare i64 @sparrow__json__integer_value_s3733771962(ptr nonnull readonly, {ptr, ptr}, i64, i32)
declare double @sparrow__json__float_value_s3842019328(ptr nonnull readonly, {ptr, ptr}, double, i32)
declare i8 @sparrow__json__boolean_value_s3642084594(ptr nonnull readonly, {ptr, ptr}, i8, i32)
declare i32 @sparrow__json__length_s2492444813(ptr nonnull readonly, {ptr, ptr}, i32)
declare ptr @sparrow__json__required_s2395580118({ptr, ptr}, i8, i32, i32, i64, i64)
declare ptr @sparrow__json__optional_s2395580118({ptr, ptr}, i8, i32, i32, i64, i64)
declare {ptr, ptr} @sparrow__json__problem_s3900233084(ptr nonnull readonly, {ptr, ptr}, i32)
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
declare ptr @sparrow__jwt__to_key_s3015147798({ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__sign_s2615897632(ptr nonnull readonly dereferenceable(149), {ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__sign_subject_s3678209258(ptr nonnull readonly dereferenceable(149), {ptr, ptr}, i64, i64)
declare void @sparrow__jwt__verify_s3987756841(ptr nonnull readonly dereferenceable(149), {ptr, ptr}, i64, ptr nonnull, ptr nonnull dereferenceable(1), i8)
declare {ptr, ptr} @sparrow__jwt__bearer_token_s2511072277({ptr, ptr})
@sparrow__jwt__key_sets__empty_set = external global ptr
declare ptr @sparrow__jwt__key_sets__parse_jwks_s2945088896({ptr, ptr})
declare void @sparrow__jwt__key_sets__add_s2745444797(ptr nonnull dereferenceable(16), {ptr, ptr}, ptr nonnull readonly dereferenceable(13))
declare i32 @sparrow__jwt__key_sets__count_s3531484657(ptr nonnull readonly dereferenceable(16))
declare i8 @sparrow__jwt__key_sets__has_key_s2508671827(ptr nonnull readonly dereferenceable(16), {ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__key_sets__key_id_of_s2511072277({ptr, ptr})
declare void @sparrow__jwt__key_sets__verify_s2620633913(ptr nonnull readonly dereferenceable(16), {ptr, ptr}, i64, ptr nonnull, ptr nonnull dereferenceable(1), i8)
declare {ptr, ptr} @sparrow__jwt__key_sets__sign_s3410771930(ptr nonnull readonly dereferenceable(13), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__key_sets__algorithm_of_s2924439969(i8)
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
@sparrow__postgres__bool_oid = external global i32
@sparrow__postgres__bytea_oid = external global i32
@sparrow__postgres__int8_oid = external global i32
@sparrow__postgres__int2_oid = external global i32
@sparrow__postgres__int4_oid = external global i32
@sparrow__postgres__text_oid = external global i32
@sparrow__postgres__json_oid = external global i32
@sparrow__postgres__float4_oid = external global i32
@sparrow__postgres__float8_oid = external global i32
@sparrow__postgres__timestamptz_oid = external global i32
@sparrow__postgres__bool_array_oid = external global i32
@sparrow__postgres__int4_array_oid = external global i32
@sparrow__postgres__text_array_oid = external global i32
@sparrow__postgres__int8_array_oid = external global i32
@sparrow__postgres__no_parameters = external global ptr
@sparrow__postgres__no_state = external global ptr
@sparrow__postgres__unique_violation = external global ptr
@sparrow__postgres__foreign_key_violation = external global ptr
@sparrow__postgres__not_null_violation = external global ptr
@sparrow__postgres__check_violation = external global ptr
@sparrow__postgres__serialization_failure = external global ptr
declare void @sparrow__postgres__connect_s2398935535(ptr nonnull dereferenceable(643), {ptr, ptr})
declare void @sparrow__postgres__disconnect_s2757904373(ptr nonnull dereferenceable(643))
declare i8 @sparrow__postgres__is_connected_s2166706520(ptr nonnull readonly dereferenceable(643))
declare void @sparrow__postgres__prepare_s2780895088(ptr nonnull dereferenceable(643), ptr nonnull readonly)
declare void @sparrow__postgres__prepare_s3636318809(ptr nonnull dereferenceable(643), {ptr, ptr})
declare void @sparrow__postgres__run_script_s4263024952(ptr nonnull dereferenceable(643), {ptr, ptr}, ptr nonnull dereferenceable(27))
declare void @sparrow__postgres__bind_s2780895088(ptr nonnull dereferenceable(643), ptr nonnull readonly)
declare void @sparrow__postgres__add_parameter_s2259749591(ptr nonnull dereferenceable(643), {ptr, ptr})
declare void @sparrow__postgres__add_parameter_s2155834782(ptr nonnull dereferenceable(643), i64)
declare void @sparrow__postgres__add_parameter_s2420718606(ptr nonnull dereferenceable(643), i8)
declare void @sparrow__postgres__add_parameter_s4004566477(ptr nonnull dereferenceable(643), double)
declare void @sparrow__postgres__add_bytes_s2398935535(ptr nonnull dereferenceable(643), {ptr, ptr})
declare void @sparrow__postgres__add_timestamp_s3285856434(ptr nonnull dereferenceable(643), i64)
declare void @sparrow__postgres__add_null_s2757904373(ptr nonnull dereferenceable(643))
declare void @sparrow__postgres__begin_array_s2430196439(ptr nonnull dereferenceable(643), i32, i32)
declare void @sparrow__postgres__add_element_s2259749591(ptr nonnull dereferenceable(643), {ptr, ptr})
declare void @sparrow__postgres__add_element_s2155834782(ptr nonnull dereferenceable(643), i64)
declare void @sparrow__postgres__end_array_s2757904373(ptr nonnull dereferenceable(643))
declare void @sparrow__postgres__execute_s2757904373(ptr nonnull dereferenceable(643))
declare void @sparrow__postgres__sync_s2757904373(ptr nonnull dereferenceable(643))
declare void @sparrow__postgres__flush_s2757904373(ptr nonnull dereferenceable(643))
declare void @sparrow__postgres__discard_unsent_s2757904373(ptr nonnull dereferenceable(643))
declare void @sparrow__postgres__read_results_s2329365893(ptr nonnull dereferenceable(643), ptr nonnull, i8)
declare void @sparrow__postgres__fetch_s3370847276(ptr nonnull dereferenceable(643), ptr nonnull dereferenceable(27))
declare void @sparrow__postgres__try_flush_s2420718606(ptr nonnull dereferenceable(643), ptr nonnull dereferenceable(1))
declare void @sparrow__postgres__try_read_results_s2409671110(ptr nonnull dereferenceable(643), ptr nonnull, ptr nonnull dereferenceable(1), i8)
declare {ptr, ptr} @sparrow__postgres__last_failure_s3270646737(ptr nonnull readonly dereferenceable(643))
declare i64 @sparrow__postgres__field_at_s2571443234(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(27), i32, i32)
declare i32 @sparrow__postgres__column_of_s2675760035(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(27), {ptr, ptr})
declare {ptr, ptr} @sparrow__postgres__column_name_s3643099979(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(27), i32)
declare i32 @sparrow__postgres__column_type_s2821901784(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(27), i32)
declare i64 @sparrow__postgres__field_at_s2300245703(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(27), i32, {ptr, ptr})
declare i8 @sparrow__postgres__is_null_s2207201480(ptr nonnull readonly dereferenceable(8))
declare {ptr, ptr} @sparrow__postgres__text_s4031647431(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8))
declare {ptr, ptr} @sparrow__postgres__bytes_s2699256703(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8))
declare i64 @sparrow__postgres__integer_value_s4105181870(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8))
declare i8 @sparrow__postgres__boolean_value_s3038736030(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8))
declare double @sparrow__postgres__float_value_s2917884477(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8))
declare i64 @sparrow__postgres__timestamp_value_s2257032930(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8))
declare i32 @sparrow__postgres__element_count_s2312990496(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8))
declare i64 @sparrow__postgres__element_s2690708530(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(8), i32)
@sparrow__postgres__migrations__no_steps = external global {ptr, ptr}
declare void @sparrow__postgres__migrations__apply_s3422923412(ptr nonnull dereferenceable(643), {ptr, ptr})
declare i32 @sparrow__postgres__migrations__version_s2947844262(ptr nonnull dereferenceable(643))
@sparrow__postgres__queries__no_parameter_values = external global ptr
declare ptr @sparrow__postgres__queries___2b_s3969984844({ptr, ptr})
declare ptr @sparrow__postgres__queries___2b_s3941850523(i64)
declare ptr @sparrow__postgres__queries___2b_s4160635959(i32)
declare ptr @sparrow__postgres__queries___2b_s3123432621(i8)
declare ptr @sparrow__postgres__queries___2b_s3314490994(double)
declare ptr @sparrow__postgres__queries__bytes_s3145085330({ptr, ptr})
declare ptr @sparrow__postgres__queries__timestamp_s3577763565(i64)
declare ptr @sparrow__postgres__queries__null_value_s2980896690()
declare void @sparrow__postgres__queries__query_s4166428619(ptr nonnull dereferenceable(643), ptr nonnull readonly, {ptr, ptr}, ptr nonnull dereferenceable(27))
declare void @sparrow__postgres__queries__query_s2548181581(ptr nonnull dereferenceable(643), ptr nonnull readonly, ptr nonnull dereferenceable(27))
declare i32 @sparrow__postgres__queries__number_s4188958548(ptr nonnull readonly dereferenceable(39))
declare i64 @sparrow__postgres__queries__field_s2269584437(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare i64 @sparrow__postgres__queries__field_s2318209668(ptr nonnull readonly dereferenceable(39), i32)
declare i8 @sparrow__postgres__queries__is_null_s4097167374(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare {ptr, ptr} @sparrow__postgres__queries__text_s4014048983(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare {ptr, ptr} @sparrow__postgres__queries__bytes_s3659443695(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare i64 @sparrow__postgres__queries__integer_value_s3334482334(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare i8 @sparrow__postgres__queries__boolean_value_s4097167374(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare double @sparrow__postgres__queries__float_value_s2558276045(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare i64 @sparrow__postgres__queries__timestamp_value_s2603762866(ptr nonnull readonly dereferenceable(39), {ptr, ptr})
declare i8 @sparrow__postgres__queries__is_null_s2467559801(ptr nonnull readonly dereferenceable(39), i32)
declare {ptr, ptr} @sparrow__postgres__queries__text_s2766325874(ptr nonnull readonly dereferenceable(39), i32)
declare {ptr, ptr} @sparrow__postgres__queries__bytes_s2947122328(ptr nonnull readonly dereferenceable(39), i32)
declare i64 @sparrow__postgres__queries__integer_value_s2488845083(ptr nonnull readonly dereferenceable(39), i32)
declare i8 @sparrow__postgres__queries__boolean_value_s2467559801(ptr nonnull readonly dereferenceable(39), i32)
declare double @sparrow__postgres__queries__float_value_s3800095892(ptr nonnull readonly dereferenceable(39), i32)
declare i64 @sparrow__postgres__queries__timestamp_value_s3024398505(ptr nonnull readonly dereferenceable(39), i32)
declare i8 @sparrow__postgres__queries__has_element_s3657078450(ptr nonnull readonly dereferenceable(39))
declare i312 @sparrow__postgres__queries__rows_s2600542902(ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(27))
declare void @sparrow__postgres__queries__reader_s2895587759(i32, ptr, ptr nonnull readonly dereferenceable(643), ptr nonnull readonly dereferenceable(27))
declare i8 @sparrow__postgres__queries__next_row_s3679722495(ptr nonnull dereferenceable(39))
declare i32 @sparrow__postgres__queries__column_count_s3399328645(ptr nonnull readonly dereferenceable(39))
declare {ptr, ptr} @sparrow__postgres__queries__column_name_s2441026253(ptr nonnull readonly dereferenceable(39), i32)
declare i8 @sparrow__postgres__queries__is_null_s4187696252(ptr nonnull readonly dereferenceable(39), i32)
declare {ptr, ptr} @sparrow__postgres__queries__text_s3576626113(ptr nonnull readonly dereferenceable(39), i32)
declare i64 @sparrow__times__to_seconds_s4180690285(i64)
declare i64 @sparrow__times__to_microseconds_s2798457269(i64)
declare i192 @sparrow__times__rfc3339_s3411323312(i64)
declare void @sparrow__times__parse_rfc3339_s3688438107({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i232 @sparrow__times__http_date_s3849867844(i64)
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

  ; [note_routes.adb:23:4]
  ; VAR Issuer_Url : ptr
@note_routes__issuer_url = global [24 x i8] zeroinitializer, align 8
  ; [note_routes.adb:24:4]
  ; VAR Database_Url : ptr
@note_routes__database_url = global [24 x i8] zeroinitializer, align 8
; Protected object: Trusted
@note_routes__trusted = global [72 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Trusted

; ============================================================
; PROCEDURE Replace
  ; [note_routes.adb:41:7]
; ============================================================
define void @note_routes__trusted__replace_s3431067449(ptr %__po, ptr nonnull readonly nocapture dereferenceable(16) %p0, i64 %p1) personality ptr @__ada_personality {
entry:
  %now_s15405 = alloca i64
  %t16 = alloca ptr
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
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %note_routes__trusted__current_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %note_routes__trusted__when_at_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  %keys_s15404 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %now_s15405
  ; [note_routes.adb:42:10]
  ; ASSIGN Current :=
  %stack.now.9 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.10 = ptrtoint ptr %stack.now.9 to i64
  %frame.reaches = sub i64 %stack.now.addr.10, 16  ; where this frame reaches
  %stack.floor.12 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.13 = icmp ugt i64 %frame.reaches, %stack.floor.12
  br i1 %stack.fits.13, label %L4, label %L3, !prof !1  ; stack extent probe
L3:
  call void @__ada_stack_check(i64 16)  ; storage exhaustion check
  br label %L4
L4:
  %t14 = alloca i8, i64 16, align 16  ; anonymous object of an assignment
  call void asm sideeffect "", "r"(ptr %t14)
  call void @llvm.memcpy.p0.p0.i64(ptr %t14, ptr %keys_s15404, i64 16, i1 false)
  call void @sparrow__jwt__key_sets__key_set.adjust(ptr %t14)
  %t15 = call ptr @__ada_master_current()
  store ptr %t15, ptr %t16
  br label %L5
L7:
  %t17 = load ptr, ptr %t16
  call void @__ada_master_unwind(ptr %t17)
  br label %L6
L5:
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %note_routes__trusted__current_s0)
          to label %L9 unwind label %L8
L9:
  call void @llvm.memcpy.p0.p0.i64(ptr %note_routes__trusted__current_s0, ptr %t14, i64 16, i1 false)
  invoke void @sparrow__jwt__key_sets__key_set.adjust(ptr %note_routes__trusted__current_s0)
          to label %L10 unwind label %L8
L10:
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %t14)
          to label %L11 unwind label %L8
L11:
  br label %L12
L8:
  %t18 = landingpad { ptr, i32 }
          cleanup
  br label %L7
L6:
  store i8 1, ptr @__finalize_failed
  br label %L12
L12:
  %t19 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L13, label %L14, !prof !0
L13:
  br label %L15
L15:
  %t21 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t21)  ; Finalize or Adjust propagated an exception in an assignment
  unreachable
L14:
  ; [note_routes.adb:43:10]
  ; ASSIGN When_At :=
  %t22 = load i64, ptr %now_s15405
  ; bound check omitted: the operands confine the value to Unix_Seconds
  store i64 %t22, ptr %note_routes__trusted__when_at_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Mark
  ; [note_routes.adb:45:7]
; ============================================================
define void @note_routes__trusted__mark_s2277500266(ptr %__po, i64 %p0) nounwind uwtable {
entry:
  %now_s15406 = alloca i64
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %note_routes__trusted__current_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %note_routes__trusted__when_at_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  store i64 %p0, ptr %now_s15406
  ; [note_routes.adb:46:10]
  ; ASSIGN When_At :=
  %t6 = load i64, ptr %now_s15406
  ; bound check omitted: the operands confine the value to Unix_Seconds
  store i64 %t6, ptr %note_routes__trusted__when_at_s0  ; assignment
  ret void
}


; ============================================================
; FUNCTION Keys
  ; [note_routes.adb:48:7]
; ============================================================
define ptr @note_routes__trusted__keys_s3780942240(ptr %__po) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L19, label %L18, !prof !1  ; stack extent probe
L18:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L19
L19:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %note_routes__trusted__current_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %note_routes__trusted__when_at_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  ; [note_routes.adb:48:40]
  ; RETURN from Keys
  %t6 = call ptr @__ada_sec_stack_alloc(i64 16)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t6, ptr %note_routes__trusted__current_s0, i64 16, i1 false)  ; record return copy
  call void @sparrow__jwt__key_sets__key_set.adjust(ptr %t6)
  ret ptr %t6
}


; ============================================================
; FUNCTION Fetched
  ; [note_routes.adb:49:7]
; ============================================================
define i64 @note_routes__trusted__fetched_s3240360202(ptr %__po) inlinehint nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %note_routes__trusted__current_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %note_routes__trusted__when_at_s0 = getelementptr i8, ptr %__po, i64 64  ; protected component
  ; [note_routes.adb:49:48]
  ; RETURN from Fetched
  %t6 = load i64, ptr %note_routes__trusted__when_at_s0
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ret i64 %t6
}


; ============================================================
; PROCEDURE Fetch_Keys
  ; [note_routes.adb:53:4]
; ============================================================
define void @note_routes__fetch_keys_s2277500266(i64 %p0) personality ptr @__ada_personality {
entry:
  %now_s15408 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %url_s15409 = alloca {ptr, ptr}
  %answer_s15410 = alloca [1677 x i8], align 8  ; record type
  %t131 = alloca i64  ; element index
  %t229 = alloca ptr
  %t240 = alloca ptr
  %t274 = alloca ptr
  %ss.mark.286 = alloca { ptr, i64, i64 }
  %t288 = alloca i32  ; finalization cursor
  %t290 = alloca ptr
  %t292 = alloca i32  ; finalization cursor
  %t294 = alloca ptr
  %keys_s15411 = alloca [16 x i8], align 8  ; record type
  %t300 = alloca ptr  ; anonymous object
  store ptr null, ptr %t300
  %t332 = alloca ptr
  %t358 = alloca ptr
  %t372 = alloca ptr
  %problem_s15412 = alloca [220 x i8], align 8  ; record type
  %t413 = alloca ptr
  %t423 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L23, label %L22, !prof !1  ; stack extent probe
L22:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L23
L23:
  store i64 %p0, ptr %now_s15408
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L24
L26:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L25
L24:
  ; [note_routes.adb:54:7]
  ; CONST Url : {ptr, ptr}
  ; apply To_Str (function)
  %t12 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @note_routes__issuer_url)
          to label %L28 unwind label %L27
L28:
  %t13 = getelementptr [22 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds.22 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.23 = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first.24 = load i32, ptr %a1.first.addr.23
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %a.data.27 = extractvalue {ptr, ptr} %fat, 0
  %t28 = sext i32 %a1.first to i64
  %t29 = sext i32 %a1.last to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = sext i32 %a1.first.24 to i64
  %t35 = sext i32 %a1.last.26 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = add i64 %t33, %t39
  %t41 = icmp eq i64 %t33, 0
  %t42 = select i1 %t41, i32 %a1.first.24, i32 %a1.first  ; result low (null-left → right's low)
  %t43 = sext i32 %t42 to i64
  %t44 = add i64 %t43, %t40
  %t45 = sub i64 %t44, 1  ; low + total_len - 1
  %t46 = sext i32 %a1.last.26 to i64
  %t47 = select i1 %t41, i64 %t46, i64 %t45  ; result high (null-left → right's high)
  %t48 = icmp ne i64 %t40, 0
  %t50 = sext i32 2147483647 to i64
  %t51 = icmp sgt i64 %t47, %t50
  %t52 = and i1 %t51, %t48  ; upper-bound check (non-null result)
  br i1 %t52, label %L29, label %L30, !prof !0
L29:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  %t54 = inttoptr i64 %t53 to ptr
  store ptr %t54, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t55 = load ptr, ptr @__pending_detail
  store ptr %t55, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L30:
  %a.block.bytes = add i64 %t40, 8  ; bounds and elements together
  %stack.now.57 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.58 = ptrtoint ptr %stack.now.57 to i64
  %frame.reaches = sub i64 %stack.now.addr.58, %a.block.bytes  ; where this frame reaches
  %stack.floor.60 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.61 = icmp ugt i64 %frame.reaches, %stack.floor.60
  br i1 %stack.fits.61, label %L32, label %L31, !prof !1  ; stack extent probe
L31:
  invoke void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
          to label %L33 unwind label %L27
L33:
  br label %L32
L32:
  %t62 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t62)
  %a.data.63 = getelementptr i8, ptr %t62, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.63, ptr %a.data, i64 %t33, i1 false)
  %t64 = getelementptr i8, ptr %a.data.63, i64 %t33
  call void @llvm.memcpy.p0.p0.i64(ptr %t64, ptr %a.data.27, i64 %t39, i1 false)
  %t65 = trunc i64 %t47 to i32
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %t62, i32 0
  store i32 %t42, ptr %a1.first.addr.66
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %t62, i32 1
  store i32 %t65, ptr %a1.last.addr.67
  %fat.data.68 = insertvalue {ptr, ptr} undef, ptr %a.data.63, 0
  %fat.69 = insertvalue {ptr, ptr} %fat.data.68, ptr %t62, 1
  store {ptr, ptr} %fat.69, ptr %url_s15409  ; the object IS the result
  ; [note_routes.adb:55:7]
  ; VAR Answer : ptr
  %t70 = getelementptr i8, ptr %answer_s15410, i64 0
  call void @llvm.memset.p0.i64(ptr %t70, i8 0, i64 1677, i1 false)  ; cleared
  %t71 = getelementptr i8, ptr %answer_s15410, i64 0
  %t72 = add i32 0, 0
  %t75 = icmp sge i32 %t72, 0
  %t76 = icmp sle i32 %t72, 2147483647
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L35, label %L34, !prof !1
L34:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  %t79 = inttoptr i64 %t78 to ptr
  store ptr %t79, ptr @__current_exception  ; bound check
  %t80 = load ptr, ptr @__pending_detail
  store ptr %t80, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L35:
  %t81 = getelementptr i8, ptr %t71, i64 4  ; Status default
  store i32 %t72, ptr %t81
  %t82 = add i32 0, 0
  %t85 = icmp sge i32 %t82, 0
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L37, label %L36, !prof !1
L36:
  %t88 = ptrtoint ptr @__exc.constraint_error to i64
  %t89 = inttoptr i64 %t88 to ptr
  store ptr %t89, ptr @__current_exception  ; bound check
  %t90 = load ptr, ptr @__pending_detail
  store ptr %t90, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L37:
  %t91 = getelementptr i8, ptr %t71, i64 8  ; Version default
  store i32 %t82, ptr %t91
  %t92 = getelementptr i8, ptr %t71, i64 12  ; Head
  %t93 = add i32 0, 0
  %t96 = icmp sge i32 %t93, 0
  %t97 = icmp sle i32 %t93, 2147483647
  %t98 = and i1 %t96, %t97
  br i1 %t98, label %L39, label %L38, !prof !1
L38:
  %t99 = ptrtoint ptr @__exc.constraint_error to i64
  %t100 = inttoptr i64 %t99 to ptr
  store ptr %t100, ptr @__current_exception  ; bound check
  %t101 = load ptr, ptr @__pending_detail
  store ptr %t101, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L39:
  %t102 = getelementptr i8, ptr %t92, i64 16  ; Length default
  store i32 %t93, ptr %t102
  %t104 = getelementptr i8, ptr %t92, i64 20  ; Overflowed default
  store i8 0, ptr %t104
  %t105 = getelementptr i8, ptr %t92, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t105  ; access default = null
  %t106 = getelementptr i8, ptr %t71, i64 33  ; Parsed
  %t108 = getelementptr i8, ptr %t106, i64 0  ; Outcome
  store i8 1, ptr %t108
  %t111 = sext i8 1 to i32
  %t112 = icmp sge i32 %t111, 0
  %t113 = icmp sle i32 %t111, 2
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L41, label %L40, !prof !1
L40:
  %t115 = ptrtoint ptr @__exc.constraint_error to i64
  %t116 = inttoptr i64 %t115 to ptr
  store ptr %t116, ptr @__current_exception  ; bound check
  %t117 = load ptr, ptr @__pending_detail
  store ptr %t117, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L41:
  %t118 = getelementptr i8, ptr %t106, i64 0  ; field
  %t119 = load i8, ptr %t118  ; .Outcome
  %t120 = getelementptr i8, ptr %t106, i64 0  ; Outcome disc bind
  %t122 = icmp eq i8 %t119, 0
  br i1 %t122, label %L42, label %L43
L42:
  br label %L43
L43:
  %t124 = icmp eq i8 %t119, 0
  br i1 %t124, label %L44, label %L45
L44:
  br label %L45
L45:
  %t126 = icmp eq i8 %t119, 0
  br i1 %t126, label %L46, label %L47
L46:
  %t129 = getelementptr i8, ptr %t106, i64 9  ; Headers
  %t133 = icmp uge i64 0, 100
  br i1 %t133, label %L51, label %L48, !prof !5  ; -> loop.exit / loop.init
L48:
  store i64 0, ptr %t131
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L49
L49:
  %t135 = load i64, ptr %t131
  %t136 = mul i64 %t135, 16
  %t137 = getelementptr i8, ptr %t129, i64 %t136
  %t138 = getelementptr i8, ptr %t137, i64 0  ; Name
  %t139 = add i32 0, 1
  %t142 = icmp sge i32 %t139, 1
  %t143 = icmp sle i32 %t139, 2147483647
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L53, label %L52, !prof !1
L52:
  %t145 = ptrtoint ptr @__exc.constraint_error to i64
  %t146 = inttoptr i64 %t145 to ptr
  store ptr %t146, ptr @__current_exception  ; bound check
  %t147 = load ptr, ptr @__pending_detail
  store ptr %t147, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L53:
  %t148 = getelementptr i8, ptr %t138, i64 0  ; First default
  store i32 %t139, ptr %t148
  %t149 = add i32 0, 0
  %t152 = icmp sge i32 %t149, 0
  %t153 = icmp sle i32 %t149, 2147483647
  %t154 = and i1 %t152, %t153
  br i1 %t154, label %L55, label %L54, !prof !1
L54:
  %t155 = ptrtoint ptr @__exc.constraint_error to i64
  %t156 = inttoptr i64 %t155 to ptr
  store ptr %t156, ptr @__current_exception  ; bound check
  %t157 = load ptr, ptr @__pending_detail
  store ptr %t157, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L55:
  %t158 = getelementptr i8, ptr %t138, i64 4  ; Last default
  store i32 %t149, ptr %t158
  %t159 = getelementptr i8, ptr %t137, i64 8  ; Value
  %t160 = add i32 0, 1
  %t163 = icmp sge i32 %t160, 1
  %t164 = icmp sle i32 %t160, 2147483647
  %t165 = and i1 %t163, %t164
  br i1 %t165, label %L57, label %L56, !prof !1
L56:
  %t166 = ptrtoint ptr @__exc.constraint_error to i64
  %t167 = inttoptr i64 %t166 to ptr
  store ptr %t167, ptr @__current_exception  ; bound check
  %t168 = load ptr, ptr @__pending_detail
  store ptr %t168, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L57:
  %t169 = getelementptr i8, ptr %t159, i64 0  ; First default
  store i32 %t160, ptr %t169
  %t170 = add i32 0, 0
  %t173 = icmp sge i32 %t170, 0
  %t174 = icmp sle i32 %t170, 2147483647
  %t175 = and i1 %t173, %t174
  br i1 %t175, label %L59, label %L58, !prof !1
L58:
  %t176 = ptrtoint ptr @__exc.constraint_error to i64
  %t177 = inttoptr i64 %t176 to ptr
  store ptr %t177, ptr @__current_exception  ; bound check
  %t178 = load ptr, ptr @__pending_detail
  store ptr %t178, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L59:
  %t179 = getelementptr i8, ptr %t159, i64 4  ; Last default
  store i32 %t170, ptr %t179
  br label %L50
L50:
  %t180 = add nuw i64 %t135, 1
  store i64 %t180, ptr %t131
  %t181 = icmp ult i64 %t180, 100
  br i1 %t181, label %L49, label %L51
L51:
  br label %L47
L47:
  %t183 = icmp eq i8 %t119, 0
  br i1 %t183, label %L60, label %L61
L60:
  br label %L61
L61:
  %t185 = icmp eq i8 %t119, 0
  br i1 %t185, label %L62, label %L63
L62:
  br label %L63
L63:
  %t187 = icmp eq i8 %t119, 0
  br i1 %t187, label %L64, label %L65
L64:
  br label %L65
L65:
  %t189 = icmp eq i8 %t119, 0
  br i1 %t189, label %L66, label %L67
L66:
  br label %L67
L67:
  %t191 = icmp eq i8 %t119, 0
  br i1 %t191, label %L68, label %L69
L68:
  %t194 = icmp sgt i8 1, 100
  br i1 %t194, label %L70, label %L71
L71:
  %t197 = sext i8 1 to i32
  %t198 = icmp sge i32 %t197, 1
  %t199 = icmp sle i32 %t197, 100
  %t200 = and i1 %t198, %t199
  br i1 %t200, label %L73, label %L72, !prof !1
L72:
  %t201 = ptrtoint ptr @__exc.constraint_error to i64
  %t202 = inttoptr i64 %t201 to ptr
  store ptr %t202, ptr @__current_exception  ; bound check
  %t203 = load ptr, ptr @__pending_detail
  store ptr %t203, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L73:
  %t206 = sext i8 100 to i32
  %t207 = icmp sge i32 %t206, 1
  %t208 = icmp sle i32 %t206, 100
  %t209 = and i1 %t207, %t208
  br i1 %t209, label %L75, label %L74, !prof !1
L74:
  %t210 = ptrtoint ptr @__exc.constraint_error to i64
  %t211 = inttoptr i64 %t210 to ptr
  store ptr %t211, ptr @__current_exception  ; bound check
  %t212 = load ptr, ptr @__pending_detail
  store ptr %t212, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L75:
  br label %L70
L70:
  br label %L69
L69:
  %t213 = getelementptr i8, ptr %t71, i64 1656  ; Content
  %t214 = add i32 0, 0
  %t217 = icmp sge i32 %t214, 0
  %t218 = icmp sle i32 %t214, 2147483647
  %t219 = and i1 %t217, %t218
  br i1 %t219, label %L77, label %L76, !prof !1
L76:
  %t220 = ptrtoint ptr @__exc.constraint_error to i64
  %t221 = inttoptr i64 %t220 to ptr
  store ptr %t221, ptr @__current_exception  ; bound check
  %t222 = load ptr, ptr @__pending_detail
  store ptr %t222, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L26
L77:
  %t223 = getelementptr i8, ptr %t213, i64 16  ; Length default
  store i32 %t214, ptr %t223
  %t225 = getelementptr i8, ptr %t213, i64 20  ; Overflowed default
  store i8 0, ptr %t225
  %t226 = getelementptr i8, ptr %t213, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t226  ; access default = null
  invoke void @sparrow__client__response.initialize(ptr %answer_s15410)
          to label %L78 unwind label %L27
L78:
  store i32 1, ptr %t7
  ; -- setup exception handler for statement part
  %t228 = call ptr @__ada_master_current()
  store ptr %t228, ptr %t229
  br label %L80
L82:
  %t230 = load ptr, ptr %t229
  call void @__ada_master_unwind(ptr %t230)
  br label %L81
L80:
  ; -- BEGIN statements (covered by handler)
  ; [note_routes.adb:57:7]
  ; CALL Mark
  ; apply Mark (procedure)
  %t231 = load i64, ptr %now_s15408
  %t232 = load i1, ptr @note_routes__trusted__mark_s2277500266.elab  ; access-before-elaboration flag of Mark
  br i1 %t232, label %L85, label %L84, !prof !1
L84:
  %t233 = ptrtoint ptr @__exc.program_error to i64
  %t234 = inttoptr i64 %t233 to ptr
  store ptr %t234, ptr @__current_exception  ; subprogram body not yet elaborated
  %t235 = load ptr, ptr @__pending_detail
  store ptr %t235, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L82
L85:
  %t237 = add i32 0, 0  ; static level
  %t238 = getelementptr i8, ptr @note_routes__trusted, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t237, ptr %t238 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @note_routes__trusted)
  %t239 = call ptr @__ada_master_current()
  store ptr %t239, ptr %t240
  br label %L87
L89:
  %t241 = load ptr, ptr %t240
  call void @__ada_master_unwind(ptr %t241)
  br label %L88
L87:
  call void @note_routes__trusted__mark_s2277500266(ptr @note_routes__trusted, i64 %t231)
  call void @__ada_prot_unlock(ptr @note_routes__trusted)
  br label %L86
L88:
  call void @__ada_prot_unlock(ptr @note_routes__trusted)
  br label %L82  ; reraise into the enclosing frame
L86:
  ; [note_routes.adb:58:7]
  ; CALL Get
  ; apply Get (procedure)
  %t242 = load {ptr, ptr}, ptr %url_s15409
  %t244 = getelementptr [24 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.245 = insertvalue {ptr, ptr} undef, ptr %t244, 0
  %fat.246 = insertvalue {ptr, ptr} %fat.data.245, ptr @.bnd2, 1
  invoke void @sparrow__client__get_s3337539119({ptr, ptr} %t242, ptr %answer_s15410, {ptr, ptr} %fat.246, ptr @sparrow__client__default_settings)
          to label %L91 unwind label %L83
L91:
  ; [note_routes.adb:59:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Status (function)
  %t249 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s15410)
          to label %L93 unwind label %L83
L93:
  %t250 = add i32 0, 200
  %t251 = icmp ne i32 %t249, %t250
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br i1 %t253, label %L94, label %L95  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L94:
  ; [note_routes.adb:60:10]
  ; CALL Warning
  ; apply Warning (procedure)
  %t254 = getelementptr [30 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.255 = insertvalue {ptr, ptr} undef, ptr %t254, 0
  %fat.256 = insertvalue {ptr, ptr} %fat.data.255, ptr @.bnd3, 1
  ; apply Field (function)
  %t257 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.258 = insertvalue {ptr, ptr} undef, ptr %t257, 0
  %fat.259 = insertvalue {ptr, ptr} %fat.data.258, ptr @.bnd4, 1
  %t260 = load {ptr, ptr}, ptr %url_s15409
  %t261 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.259, {ptr, ptr} %t260)
          to label %L96 unwind label %L83
L96:
  ; apply Field (function)
  %t262 = getelementptr [6 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.263 = insertvalue {ptr, ptr} undef, ptr %t262, 0
  %fat.264 = insertvalue {ptr, ptr} %fat.data.263, ptr @.bnd5, 1
  ; apply Long (type conversion)
  ; apply Status (function)
  %t266 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s15410)
          to label %L97 unwind label %L83
L97:
  ; bound check omitted: the operands confine the value to Long
  %t267 = sext i32 %t266 to i64
  %t268 = invoke {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr} %fat.264, i64 %t267)
          to label %L98 unwind label %L83
L98:
  %t269 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t270 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t271 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t272 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__warning_s3689801159({ptr, ptr} %fat.256, {ptr, ptr} %t261, {ptr, ptr} %t268, {ptr, ptr} %t269, {ptr, ptr} %t270, {ptr, ptr} %t271, {ptr, ptr} %t272)
          to label %L99 unwind label %L83
L99:
  ; [note_routes.adb:62:10]
  ; RETURN from Fetch_Keys
  %t273 = call ptr @__ada_master_current()
  store ptr %t273, ptr %t274
  br label %L100
L102:
  %t275 = load ptr, ptr %t274
  call void @__ada_master_unwind(ptr %t275)
  br label %L101
L100:
  br label %L104
L104:
  %t276 = load i32, ptr %t7
  switch i32 %t276, label %L105 [ i32 1, label %L106 ]
L106:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s15410)
          to label %L107 unwind label %L103
L107:
  br label %L104
L103:
  %t279 = landingpad { ptr, i32 }
          cleanup
  br label %L102
L101:
  store i8 1, ptr @__finalize_failed
  br label %L104
L105:
  %t280 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t281 = icmp ne i8 %t280, 0
  br i1 %t281, label %L108, label %L109, !prof !0
L108:
  %t282 = ptrtoint ptr @__exc.program_error to i64
  %t283 = inttoptr i64 %t282 to ptr
  store ptr %t283, ptr @__current_exception  ; a Finalize propagated an exception
  %t284 = load ptr, ptr @__pending_detail
  store ptr %t284, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L82
L109:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L95:
  br label %L92
  ; -- END IF
L92:
  ; [note_routes.adb:64:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.287 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.287, ptr %ss.mark.286
  store i32 0, ptr %t288
  %t289 = call ptr @__ada_master_current()
  store ptr %t289, ptr %t290
  br label %L110
L112:
  %t291 = load ptr, ptr %t290
  call void @__ada_master_unwind(ptr %t291)
  br label %L111
L110:
  store i32 0, ptr %t292
  %t293 = call ptr @__ada_master_current()
  store ptr %t293, ptr %t294
  br label %L114
L116:
  %t295 = load ptr, ptr %t294
  call void @__ada_master_unwind(ptr %t295)
  br label %L115
L114:
  ; [note_routes.adb:65:10]
  ; CONST Keys : ptr
  ; apply Parse_Jwks (function)
  ; apply Content (function)
  %t298 = invoke {ptr, ptr} @sparrow__client__content_s4030174306(ptr %answer_s15410)
          to label %L118 unwind label %L117
L118:
  %t299 = invoke ptr @sparrow__jwt__key_sets__parse_jwks_s2945088896({ptr, ptr} %t298)
          to label %L119 unwind label %L117
L119:
  store ptr %t299, ptr %t300
  store i32 1, ptr %t292
  call void @llvm.memmove.p0.p0.i64(ptr %keys_s15411, ptr %t299, i64 16, i1 false)
  store ptr null, ptr %t300
  store i32 0, ptr %t292
  store i32 1, ptr %t288
  br label %L120
L117:
  %t302 = landingpad { ptr, i32 }
          cleanup
  br label %L116
L115:
  br label %L112  ; reraise into the enclosing frame
L120:
  ; [note_routes.adb:67:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Count (function)
  %t304 = invoke i32 @sparrow__jwt__key_sets__count_s3531484657(ptr %keys_s15411)
          to label %L122 unwind label %L113
L122:
  %t305 = add i32 0, 0
  %t306 = icmp eq i32 %t304, %t305
  %t307 = zext i1 %t306 to i8
  %t308 = icmp ne i8 %t307, 0
  br i1 %t308, label %L123, label %L124  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L123:
  ; [note_routes.adb:68:13]
  ; CALL Warning
  ; apply Warning (procedure)
  %t309 = getelementptr [36 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.310 = insertvalue {ptr, ptr} undef, ptr %t309, 0
  %fat.311 = insertvalue {ptr, ptr} %fat.data.310, ptr @.bnd6, 1
  ; apply Field (function)
  %t312 = getelementptr [3 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.313 = insertvalue {ptr, ptr} undef, ptr %t312, 0
  %fat.314 = insertvalue {ptr, ptr} %fat.data.313, ptr @.bnd7, 1
  %t315 = load {ptr, ptr}, ptr %url_s15409
  %t316 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.314, {ptr, ptr} %t315)
          to label %L125 unwind label %L113
L125:
  %t317 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t318 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t319 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t320 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t321 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__warning_s3689801159({ptr, ptr} %fat.311, {ptr, ptr} %t316, {ptr, ptr} %t317, {ptr, ptr} %t318, {ptr, ptr} %t319, {ptr, ptr} %t320, {ptr, ptr} %t321)
          to label %L126 unwind label %L113
L126:
  br label %L121
L124:
  ; -- ELSE branch
  ; [note_routes.adb:70:13]
  ; CALL Replace
  ; apply Replace (procedure)
  %t323 = load i64, ptr %now_s15408
  %t324 = load i1, ptr @note_routes__trusted__replace_s3431067449.elab  ; access-before-elaboration flag of Replace
  br i1 %t324, label %L128, label %L127, !prof !1
L127:
  %t325 = ptrtoint ptr @__exc.program_error to i64
  %t326 = inttoptr i64 %t325 to ptr
  store ptr %t326, ptr @__current_exception  ; subprogram body not yet elaborated
  %t327 = load ptr, ptr @__pending_detail
  store ptr %t327, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L112
L128:
  %t329 = add i32 0, 0  ; static level
  %t330 = getelementptr i8, ptr @note_routes__trusted, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t329, ptr %t330 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @note_routes__trusted)
  %t331 = call ptr @__ada_master_current()
  store ptr %t331, ptr %t332
  br label %L130
L132:
  %t333 = load ptr, ptr %t332
  call void @__ada_master_unwind(ptr %t333)
  br label %L131
L130:
  invoke void @note_routes__trusted__replace_s3431067449(ptr @note_routes__trusted, ptr %keys_s15411, i64 %t323)
          to label %L134 unwind label %L133
L134:
  call void @__ada_prot_unlock(ptr @note_routes__trusted)
  br label %L129
L133:
  %t334 = landingpad { ptr, i32 }
          cleanup
  br label %L132
L131:
  call void @__ada_prot_unlock(ptr @note_routes__trusted)
  br label %L112  ; reraise into the enclosing frame
L129:
  ; [note_routes.adb:71:13]
  ; CALL Info
  ; apply Info (procedure)
  %t335 = getelementptr [19 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.336 = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat.337 = insertvalue {ptr, ptr} %fat.data.336, ptr @.bnd8, 1
  ; apply Field (function)
  %t338 = getelementptr [3 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.339 = insertvalue {ptr, ptr} undef, ptr %t338, 0
  %fat.340 = insertvalue {ptr, ptr} %fat.data.339, ptr @.bnd9, 1
  %t341 = load {ptr, ptr}, ptr %url_s15409
  %t342 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.340, {ptr, ptr} %t341)
          to label %L135 unwind label %L113
L135:
  ; apply Field (function)
  %t343 = getelementptr [4 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.344 = insertvalue {ptr, ptr} undef, ptr %t343, 0
  %fat.345 = insertvalue {ptr, ptr} %fat.data.344, ptr @.bnd10, 1
  ; apply Long (type conversion)
  ; apply Count (function)
  %t347 = invoke i32 @sparrow__jwt__key_sets__count_s3531484657(ptr %keys_s15411)
          to label %L136 unwind label %L113
L136:
  ; bound check omitted: the operands confine the value to Long
  %t348 = sext i32 %t347 to i64
  %t349 = invoke {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr} %fat.345, i64 %t348)
          to label %L137 unwind label %L113
L137:
  %t350 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t351 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t352 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t353 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__info_s3689801159({ptr, ptr} %fat.337, {ptr, ptr} %t342, {ptr, ptr} %t349, {ptr, ptr} %t350, {ptr, ptr} %t351, {ptr, ptr} %t352, {ptr, ptr} %t353)
          to label %L138 unwind label %L113
L138:
  br label %L121
  ; -- END IF
L121:
  br label %L139
L113:
  %t354 = landingpad { ptr, i32 }
          cleanup
  br label %L112
L111:
  %t355 = call i64 @__ada_current_exception()
  %t356 = load ptr, ptr @__reported_detail
  %t357 = call ptr @__ada_master_current()
  store ptr %t357, ptr %t358
  br label %L140
L142:
  %t359 = load ptr, ptr %t358
  call void @__ada_master_unwind(ptr %t359)
  br label %L141
L140:
  br label %L144
L144:
  %t360 = load i32, ptr %t288
  switch i32 %t360, label %L145 [ i32 1, label %L146 ]
L146:
  store i32 0, ptr %t288
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %keys_s15411)
          to label %L147 unwind label %L143
L147:
  br label %L144
L143:
  %t363 = landingpad { ptr, i32 }
          cleanup
  br label %L142
L141:
  store i8 1, ptr @__finalize_failed
  br label %L144
L145:
  %t364 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t365 = icmp ne i8 %t364, 0
  br i1 %t365, label %L148, label %L149, !prof !0
L148:
  %t366 = ptrtoint ptr @__exc.program_error to i64
  %t367 = inttoptr i64 %t366 to ptr
  store ptr %t367, ptr @__current_exception  ; a Finalize propagated an exception
  %t368 = load ptr, ptr @__pending_detail
  store ptr %t368, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L82
L149:
  store ptr %t356, ptr @__pending_detail  ; its message goes on too
  %t369 = inttoptr i64 %t355 to ptr
  store ptr %t369, ptr @__current_exception  ; propagates after finalization
  %t370 = load ptr, ptr @__pending_detail
  store ptr %t370, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L82
L139:
  %t371 = call ptr @__ada_master_current()
  store ptr %t371, ptr %t372
  br label %L150
L152:
  %t373 = load ptr, ptr %t372
  call void @__ada_master_unwind(ptr %t373)
  br label %L151
L150:
  br label %L154
L154:
  %t374 = load i32, ptr %t288
  switch i32 %t374, label %L155 [ i32 1, label %L156 ]
L156:
  store i32 0, ptr %t288
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %keys_s15411)
          to label %L157 unwind label %L153
L157:
  br label %L154
L153:
  %t377 = landingpad { ptr, i32 }
          cleanup
  br label %L152
L151:
  store i8 1, ptr @__finalize_failed
  br label %L154
L155:
  %t378 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t379 = icmp ne i8 %t378, 0
  br i1 %t379, label %L158, label %L159, !prof !0
L158:
  %t380 = ptrtoint ptr @__exc.program_error to i64
  %t381 = inttoptr i64 %t380 to ptr
  store ptr %t381, ptr @__current_exception  ; a Finalize propagated an exception
  %t382 = load ptr, ptr @__pending_detail
  store ptr %t382, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L82
L159:
  %ss.mark.held.383 = load { ptr, i64, i64 }, ptr %ss.mark.286
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.383)  ; secondary stack master left
  ; -- normal exit: leave the protected frame
  br label %L79
L83:
  %t384 = landingpad { ptr, i32 }
          cleanup
  br label %L82
L81:
  ; -- EXCEPTION handler entry (L81)
  %t385 = call i64 @__ada_current_exception()
  %t386 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t387 = icmp eq i64 %t385, %t386
  br i1 %t387, label %L161, label %L160
L161:
  ; [note_routes.adb:76:12]
  %t388 = getelementptr i8, ptr %problem_s15412, i64 0
  call void @llvm.memset.p0.i64(ptr %t388, i8 0, i64 20, i1 false)  ; cleared up to TEXT
  call void @__ada_occurrence_capture(ptr %problem_s15412)  ; the occurrence this handler handles
  ; [note_routes.adb:77:10]
  ; CALL Warning
  ; apply Warning (procedure)
  %t390 = getelementptr [28 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.391 = insertvalue {ptr, ptr} undef, ptr %t390, 0
  %fat.392 = insertvalue {ptr, ptr} %fat.data.391, ptr @.bnd11, 1
  ; apply Field (function)
  %t393 = getelementptr [3 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.394 = insertvalue {ptr, ptr} undef, ptr %t393, 0
  %fat.395 = insertvalue {ptr, ptr} %fat.data.394, ptr @.bnd12, 1
  %t396 = load {ptr, ptr}, ptr %url_s15409
  %t397 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.395, {ptr, ptr} %t396)
          to label %L162 unwind label %L27
L162:
  ; apply Field (function)
  %t398 = getelementptr [7 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.399 = insertvalue {ptr, ptr} undef, ptr %t398, 0
  %fat.400 = insertvalue {ptr, ptr} %fat.data.399, ptr @.bnd13, 1
  ; apply To_Str (function)
  ; apply EXCEPTION_MESSAGE (function)
  %t402 = invoke {ptr, ptr} @__ada_exception_message(ptr %problem_s15412)
          to label %L163 unwind label %L27
L163:
  %t403 = invoke {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t402)
          to label %L164 unwind label %L27
L164:
  %t404 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.400, {ptr, ptr} %t403)
          to label %L165 unwind label %L27
L165:
  %t405 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t406 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t407 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t408 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__warning_s3689801159({ptr, ptr} %fat.392, {ptr, ptr} %t397, {ptr, ptr} %t404, {ptr, ptr} %t405, {ptr, ptr} %t406, {ptr, ptr} %t407, {ptr, ptr} %t408)
          to label %L166 unwind label %L27
L166:
  br label %L79
L160:
  br label %L26  ; reraise into the enclosing frame
L79:
  br label %L167
L27:
  %t409 = landingpad { ptr, i32 }
          cleanup
  br label %L26
L25:
  %t410 = call i64 @__ada_current_exception()
  %t411 = load ptr, ptr @__reported_detail
  %t412 = call ptr @__ada_master_current()
  store ptr %t412, ptr %t413
  br label %L168
L170:
  %t414 = load ptr, ptr %t413
  call void @__ada_master_unwind(ptr %t414)
  br label %L169
L168:
  br label %L172
L172:
  %t415 = load i32, ptr %t7
  switch i32 %t415, label %L173 [ i32 1, label %L174 ]
L174:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s15410)
          to label %L175 unwind label %L171
L175:
  br label %L172
L171:
  %t418 = landingpad { ptr, i32 }
          cleanup
  br label %L170
L169:
  store i8 1, ptr @__finalize_failed
  br label %L172
L173:
  %t419 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t420 = icmp ne i8 %t419, 0
  br i1 %t420, label %L176, label %L177, !prof !0
L176:
  br label %L178
L178:
  %t421 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t421)  ; a Finalize propagated an exception
  unreachable
L177:
  store ptr %t411, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t410)  ; propagates after finalization
  unreachable
L167:
  %t422 = call ptr @__ada_master_current()
  store ptr %t422, ptr %t423
  br label %L179
L181:
  %t424 = load ptr, ptr %t423
  call void @__ada_master_unwind(ptr %t424)
  br label %L180
L179:
  br label %L183
L183:
  %t425 = load i32, ptr %t7
  switch i32 %t425, label %L184 [ i32 1, label %L185 ]
L185:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s15410)
          to label %L186 unwind label %L182
L186:
  br label %L183
L182:
  %t428 = landingpad { ptr, i32 }
          cleanup
  br label %L181
L180:
  store i8 1, ptr @__finalize_failed
  br label %L183
L184:
  %t429 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t430 = icmp ne i8 %t429, 0
  br i1 %t430, label %L187, label %L188, !prof !0
L187:
  br label %L178  ; a Finalize propagated an exception
L188:
  %ss.mark.held.431 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.431)  ; secondary stack master left
  ret void
}

  ; [note_routes.adb:84:4]
  ; CONST Steps : {ptr, ptr}
@note_routes__steps.data = linkonce_odr global [1 x [20 x i8]] zeroinitializer
@note_routes__steps.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 1 }
@note_routes__steps = linkonce_odr constant {ptr, ptr} { ptr @note_routes__steps.data, ptr @note_routes__steps.bounds }
  ; [note_routes.adb:94:4]
  ; CONST Columns : {ptr, ptr}
@note_routes__columns.data = linkonce_odr constant [56 x i8] c"id, body, extract(epoch FROM created)::bigint AS created"
@note_routes__columns.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 56 }
@note_routes__columns = linkonce_odr constant {ptr, ptr} { ptr @note_routes__columns.data, ptr @note_routes__columns.bounds }
  ; [note_routes.adb:96:4]
  ; CONST List_Notes : ptr
@note_routes__list_notes = global ptr null, align 8
  ; [note_routes.adb:98:4]
  ; CONST Find_Note : ptr
@note_routes__find_note = global ptr null, align 8
  ; [note_routes.adb:100:4]
  ; CONST Add_Note : ptr
@note_routes__add_note = global ptr null, align 8
  ; [note_routes.adb:102:4]
  ; CONST Delete_Note : ptr
@note_routes__delete_note = global ptr null, align 8
  ; [note_routes.adb:108:4]
  ; VAR Connections : ptr
@note_routes__connections = global [1024 x ptr] zeroinitializer, align 4

; ============================================================
; PROCEDURE Open_Connection
  ; [note_routes.adb:110:4]
; ============================================================
define void @note_routes__open_connection_s2335419486(i16 %p0) {
entry:
  %worker_s15425 = alloca i16
  %ss.mark = alloca { ptr, i64, i64 }
  %t62 = alloca [512 x i8]  ; array aggregate
  %t129 = alloca [4 x ptr]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L190, label %L189, !prof !1  ; stack extent probe
L189:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L190
L190:
  store i16 %p0, ptr %worker_s15425
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [note_routes.adb:111:7]
  ; ASSIGN indexed/slice :=
  %t8 = load i16, ptr %worker_s15425, !range !7
  %t9 = sext i16 %t8 to i32
  %t10 = zext i32 %t9 to i64
  %elt.offset = sub nsw i64 %t10, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset  ; &A (I)
  %t14 = call ptr @__ada_pool_allocate (ptr @__ada_pool.note_routes__connection_access, i64 643)  ; collection pool
  call void @llvm.memset.p0.i64(ptr %t14, i8 0, i64 643, i1 false)  ; access subcomponents = null
  %t16 = getelementptr i8, ptr %t14, i64 0  ; Handle default
  store i64 0, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L192, label %L191, !prof !1
L191:
  br label %L193
L193:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L192:
  %t24 = getelementptr i8, ptr %t14, i64 66  ; Field_Count default
  store i32 %t17, ptr %t24
  %t25 = add i32 0, 1
  %t28 = icmp sge i32 %t25, 1
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L195, label %L194, !prof !1
L194:
  br label %L193  ; bound check
L195:
  %t31 = getelementptr i8, ptr %t14, i64 70  ; Array_Start default
  store i32 %t25, ptr %t31
  %t32 = add i32 0, 0
  %t35 = icmp sge i32 %t32, 0
  %t36 = icmp sle i32 %t32, 2147483647
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L197, label %L196, !prof !1
L196:
  br label %L193  ; bound check
L197:
  %t38 = getelementptr i8, ptr %t14, i64 74  ; Parameters_Missing default
  store i32 %t32, ptr %t38
  %t39 = add i32 0, 0
  %t42 = icmp sge i32 %t39, 0
  %t43 = icmp sle i32 %t39, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L199, label %L198, !prof !1
L198:
  br label %L193  ; bound check
L199:
  %t45 = getelementptr i8, ptr %t14, i64 94  ; Bound_Count default
  store i32 %t39, ptr %t45
  %t46 = add i32 0, 0
  %t49 = icmp uge i32 %t46, 0
  %t50 = icmp sge i32 %t46, 0
  %t51 = and i1 %t50, %t49
  %t52 = icmp ule i32 %t46, 4294967295
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L201, label %L200, !prof !1
L200:
  br label %L193  ; bound check
L201:
  %t54 = getelementptr i8, ptr %t14, i64 98  ; Element_Type default
  store i32 %t46, ptr %t54
  %t55 = add i32 0, 0
  %t58 = icmp sge i32 %t55, 0
  %t59 = icmp sle i32 %t55, 2147483647
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L203, label %L202, !prof !1
L202:
  br label %L193  ; bound check
L203:
  %t61 = getelementptr i8, ptr %t14, i64 102  ; Elements_Missing default
  store i32 %t55, ptr %t61
  call void @llvm.memset.p0.i64(ptr %t62, i8 32, i64 512, i1 false)  ; aggregate components 0 .. 511
  %t65 = icmp ne i32 1, 1
  br i1 %t65, label %L204, label %L205, !prof !0
L204:
  br label %L193  ; record component array default does not slide
L205:
  %t66 = getelementptr i8, ptr %t14, i64 106  ; Reason default
  call void @llvm.memcpy.p0.p0.i64(ptr %t66, ptr %t62, i64 512, i1 false)  ; Reason default memcpy
  %t67 = add i32 0, 0
  %t70 = icmp sge i32 %t67, 0
  %t71 = icmp sle i32 %t67, 512
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L207, label %L206, !prof !1
L206:
  br label %L193  ; bound check
L207:
  %t73 = getelementptr i8, ptr %t14, i64 618  ; Reason_Length default
  store i32 %t67, ptr %t73
  %t74 = getelementptr i8, ptr %t14, i64 8  ; Outgoing
  %t75 = add i32 0, 0
  %t78 = icmp sge i32 %t75, 0
  %t79 = icmp sle i32 %t75, 2147483647
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L209, label %L208, !prof !1
L208:
  br label %L193  ; bound check
L209:
  %t81 = getelementptr i8, ptr %t74, i64 16  ; Length default
  store i32 %t75, ptr %t81
  %t83 = getelementptr i8, ptr %t74, i64 20  ; Overflowed default
  store i8 0, ptr %t83
  %t84 = getelementptr i8, ptr %t74, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t84  ; access default = null
  %t85 = getelementptr i8, ptr %t14, i64 29  ; Incoming
  %t86 = add i32 0, 0
  %t89 = icmp sge i32 %t86, 0
  %t90 = icmp sle i32 %t86, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L211, label %L210, !prof !1
L210:
  br label %L193  ; bound check
L211:
  %t92 = getelementptr i8, ptr %t85, i64 16  ; Length default
  store i32 %t86, ptr %t92
  %t94 = getelementptr i8, ptr %t85, i64 20  ; Overflowed default
  store i8 0, ptr %t94
  %t95 = getelementptr i8, ptr %t85, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t95  ; access default = null
  %t96 = getelementptr i8, ptr %t14, i64 50  ; Fields
  store {ptr, ptr} zeroinitializer, ptr %t96  ; access default = null
  %t97 = getelementptr i8, ptr %t14, i64 78  ; Bound_Types
  store {ptr, ptr} zeroinitializer, ptr %t97  ; access default = null
  %t100 = getelementptr i8, ptr %t14, i64 622  ; Described
  %t101 = add i32 0, 0
  %t104 = icmp sge i32 %t101, 0
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L213, label %L212, !prof !1
L212:
  br label %L193  ; bound check
L213:
  %t107 = getelementptr i8, ptr %t100, i64 16  ; Length default
  store i32 %t101, ptr %t107
  %t109 = getelementptr i8, ptr %t100, i64 20  ; Overflowed default
  store i8 0, ptr %t109
  %t110 = getelementptr i8, ptr %t100, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t110  ; access default = null
  store ptr %t14, ptr %a.elt.addr  ; assignment
  ; [note_routes.adb:112:7]
  ; CALL Connect
  ; apply Connect (procedure)
  ; apply Connections (symbol)
  %t112 = load i16, ptr %worker_s15425, !range !7
  %t113 = sext i16 %t112 to i32
  %t114 = zext i32 %t113 to i64
  %elt.offset.115 = sub nsw i64 %t114, 1  ; index - A'FIRST
  %a.elt.addr.116 = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset.115  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr.116  ; A (I)
  %t118 = icmp eq ptr %a.elt, null
  br i1 %t118, label %L214, label %L215, !prof !0
L214:
  br label %L193  ; access check (null dereference)
L215:
  ; apply To_Str (function)
  %t120 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @note_routes__database_url)
  call void @sparrow__postgres__connect_s2398935535(ptr %a.elt, {ptr, ptr} %t120)
  ; [note_routes.adb:113:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  ; apply Connections (symbol)
  %t122 = load i16, ptr %worker_s15425, !range !7
  %t123 = sext i16 %t122 to i32
  %t124 = zext i32 %t123 to i64
  %elt.offset.125 = sub nsw i64 %t124, 1  ; index - A'FIRST
  %a.elt.addr.126 = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset.125  ; &A (I)
  %a.elt.127 = load ptr, ptr %a.elt.addr.126  ; A (I)
  %t128 = icmp eq ptr %a.elt.127, null
  br i1 %t128, label %L216, label %L217, !prof !0
L216:
  br label %L193  ; access check (null dereference)
L217:
  %t131 = load ptr, ptr @note_routes__list_notes  ; storage of a record sized by its discriminants
  %t130 = getelementptr i8, ptr %t131, i64 0  ; 'Access
  %t132 = getelementptr ptr, ptr %t129, i32 0
  store ptr %t130, ptr %t132
  %t134 = load ptr, ptr @note_routes__find_note  ; storage of a record sized by its discriminants
  %t133 = getelementptr i8, ptr %t134, i64 0  ; 'Access
  %t135 = getelementptr ptr, ptr %t129, i32 1
  store ptr %t133, ptr %t135
  %t137 = load ptr, ptr @note_routes__add_note  ; storage of a record sized by its discriminants
  %t136 = getelementptr i8, ptr %t137, i64 0  ; 'Access
  %t138 = getelementptr ptr, ptr %t129, i32 2
  store ptr %t136, ptr %t138
  %t140 = load ptr, ptr @note_routes__delete_note  ; storage of a record sized by its discriminants
  %t139 = getelementptr i8, ptr %t140, i64 0  ; 'Access
  %t141 = getelementptr ptr, ptr %t129, i32 3
  store ptr %t139, ptr %t141
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 4, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t129, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__postgres__prepare_s3636318809(ptr %a.elt.127, {ptr, ptr} %fat)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Close_Connection
  ; [note_routes.adb:117:4]
; ============================================================
define void @note_routes__close_connection_s2335419486(i16 %p0) {
entry:
  %worker_s15426 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L219, label %L218, !prof !1  ; stack extent probe
L218:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L219
L219:
  store i16 %p0, ptr %worker_s15426
  ; [note_routes.adb:118:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Connections (symbol)
  %t6 = load i16, ptr %worker_s15426, !range !7
  %t7 = sext i16 %t6 to i32
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  %t12 = inttoptr i64 0 to ptr
  %t13 = icmp ne ptr %a.elt, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L221, label %L222  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L221:
  ; [note_routes.adb:119:10]
  ; CALL Disconnect
  ; apply Disconnect (procedure)
  ; apply Connections (symbol)
  %t17 = load i16, ptr %worker_s15426, !range !7
  %t18 = sext i16 %t17 to i32
  %t19 = zext i32 %t18 to i64
  %elt.offset.20 = sub nsw i64 %t19, 1  ; index - A'FIRST
  %a.elt.addr.21 = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset.20  ; &A (I)
  %a.elt.22 = load ptr, ptr %a.elt.addr.21  ; A (I)
  %t23 = icmp eq ptr %a.elt.22, null
  br i1 %t23, label %L223, label %L224, !prof !0
L223:
  br label %L225
L225:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; access check (null dereference)
  unreachable
L224:
  call void @sparrow__postgres__disconnect_s2757904373(ptr %a.elt.22)
  ; [note_routes.adb:120:10]
  ; CALL Free
  ; apply Free (procedure)
  %t26 = load i16, ptr %worker_s15426, !range !7
  %t27 = sext i16 %t26 to i32
  %t28 = zext i32 %t27 to i64
  %elt.offset.29 = sub nsw i64 %t28, 1  ; index - A'FIRST
  %a.elt.addr.30 = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset.29  ; &A (I)
  ; UNCHECKED_DEALLOCATION (intrinsic)
  %t31 = load ptr, ptr %a.elt.addr.30
  %t32 = icmp eq ptr %t31, null
  br i1 %t32, label %L226, label %L227
L227:
  %t33 = add i64 0, 643  ; designated size
  call void @__ada_pool_free (ptr @__ada_pool.note_routes__connection_access, ptr %t31, i64 %t33)
  br label %L226
L226:
  store ptr null, ptr %a.elt.addr.30
  br label %L220
L222:
  br label %L220
  ; -- END IF
L220:
  ret void
}


; ============================================================
; FUNCTION Database
  ; [note_routes.adb:125:4]
; ============================================================
define ptr @note_routes__database_s2452536810(ptr nonnull readonly dereferenceable(1651) %p0) {
entry:
  %worker_s15429 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L229, label %L228, !prof !1  ; stack extent probe
L228:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L229
L229:
  %request_s15428 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [note_routes.adb:126:7]
  ; CONST Worker : i16
  ; apply Worker (function)
  %t6 = call i16 @sparrow__http__requests__worker_s3755308694(ptr %request_s15428)
  %t9 = sext i16 %t6 to i32
  %t10 = icmp sge i32 %t9, 1
  %t11 = icmp sle i32 %t9, 1024
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L231, label %L230, !prof !1
L230:
  br label %L232
L232:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L231:
  store i16 %t6, ptr %worker_s15429
  ; [note_routes.adb:128:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Connections (symbol)
  %t15 = load i16, ptr %worker_s15429, !range !7
  %t16 = sext i16 %t15 to i32
  %t17 = zext i32 %t16 to i64
  %elt.offset = sub nsw i64 %t17, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  %t21 = inttoptr i64 0 to ptr
  %t22 = icmp eq ptr %a.elt, %t21
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Lorelse_check236
Lorelse_check236:
  br i1 %t24, label %Lorelse_done235, label %Lorelse_right234
Lorelse_right234:
  ; apply Is_Connected (function)
  ; apply Connections (symbol)
  %t26 = load i16, ptr %worker_s15429, !range !7
  %t27 = sext i16 %t26 to i32
  %t28 = zext i32 %t27 to i64
  %elt.offset.29 = sub nsw i64 %t28, 1  ; index - A'FIRST
  %a.elt.addr.30 = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset.29  ; &A (I)
  %a.elt.31 = load ptr, ptr %a.elt.addr.30  ; A (I)
  %t33 = icmp eq ptr %a.elt.31, null
  br i1 %t33, label %L237, label %L238, !prof !0
L237:
  br label %L232  ; access check (null dereference)
L238:
  %t34 = call i8 @sparrow__postgres__is_connected_s2166706520(ptr %a.elt.31)
  %t36 = icmp ne i8 %t34, 0
  %t37 = xor i1 %t36, 1
  %t35 = zext i1 %t37 to i8
  %t38 = icmp ne i8 %t35, 0
  br label %Lorelse_merge239
Lorelse_merge239:
  br label %Lorelse_done235
Lorelse_done235:
  %t39 = phi i1 [ true, %Lorelse_check236 ], [ %t38, %Lorelse_merge239 ]
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L240, label %L241  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L240:
  ; [note_routes.adb:129:10]
  ; CALL Close_Connection
  ; apply Close_Connection (procedure)
  %t42 = load i16, ptr %worker_s15429, !range !7
  call void @note_routes__close_connection_s2335419486(i16 %t42)
  ; [note_routes.adb:130:10]
  ; CALL Open_Connection
  ; apply Open_Connection (procedure)
  %t43 = load i16, ptr %worker_s15429, !range !7
  call void @note_routes__open_connection_s2335419486(i16 %t43)
  br label %L233
L241:
  br label %L233
  ; -- END IF
L233:
  ; [note_routes.adb:132:7]
  ; RETURN from Database
  ; apply Connections (symbol)
  %t45 = load i16, ptr %worker_s15429, !range !7
  %t46 = sext i16 %t45 to i32
  %t47 = zext i32 %t46 to i64
  %elt.offset.48 = sub nsw i64 %t47, 1  ; index - A'FIRST
  %a.elt.addr.49 = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset.48  ; &A (I)
  %a.elt.50 = load ptr, ptr %a.elt.addr.49  ; A (I)
  ret ptr %a.elt.50
}


; ============================================================
; FUNCTION Database_Ready
  ; [note_routes.adb:135:4]
; ============================================================
define i8 @note_routes__database_ready_s3092824268(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L243, label %L242, !prof !1  ; stack extent probe
L242:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L243
L243:
  %request_s15430 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [note_routes.adb:138:7]
  ; RETURN from Database_Ready
  ; apply Worker (function)
  %t6 = call i16 @sparrow__http__requests__worker_s3755308694(ptr %request_s15430)
  %t9 = sext i16 %t6 to i32
  %t10 = icmp sge i32 %t9, 1
  %t11 = icmp sle i32 %t9, 1024
  %t12 = and i1 %t10, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_check246
Landthen_check246:
  br i1 %t14, label %Landthen_right244, label %Landthen_done245
Landthen_right244:
  ; apply Connections (symbol)
  ; apply Worker (function)
  %t17 = call i16 @sparrow__http__requests__worker_s3755308694(ptr %request_s15430)
  %t18 = sext i16 %t17 to i32
  %index.below.first = icmp slt i32 %t18, 1
  %index.above.last = icmp sgt i32 %t18, 1024
  %t21 = or i1 %index.below.first, %index.above.last
  br i1 %t21, label %L247, label %L248, !prof !0
L247:
  br label %L249
L249:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; index check failed
  unreachable
L248:
  %t23 = zext i32 %t18 to i64
  %elt.offset = sub nsw i64 %t23, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset  ; &A (I)
  %a.elt = load ptr, ptr %a.elt.addr  ; A (I)
  %t27 = inttoptr i64 0 to ptr
  %t28 = icmp ne ptr %a.elt, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Landthen_merge250
Landthen_merge250:
  br label %Landthen_done245
Landthen_done245:
  %t31 = phi i1 [ false, %Landthen_check246 ], [ %t30, %Landthen_merge250 ]
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check253
Landthen_check253:
  br i1 %t33, label %Landthen_right251, label %Landthen_done252
Landthen_right251:
  ; apply Is_Connected (function)
  ; apply Connections (symbol)
  ; apply Worker (function)
  %t36 = call i16 @sparrow__http__requests__worker_s3755308694(ptr %request_s15430)
  %t37 = sext i16 %t36 to i32
  %index.below.first.38 = icmp slt i32 %t37, 1
  %index.above.last.39 = icmp sgt i32 %t37, 1024
  %t40 = or i1 %index.below.first.38, %index.above.last.39
  br i1 %t40, label %L254, label %L255, !prof !0
L254:
  br label %L249  ; index check failed
L255:
  %t41 = zext i32 %t37 to i64
  %elt.offset.42 = sub nsw i64 %t41, 1  ; index - A'FIRST
  %a.elt.addr.43 = getelementptr inbounds ptr, ptr @note_routes__connections, i64 %elt.offset.42  ; &A (I)
  %a.elt.44 = load ptr, ptr %a.elt.addr.43  ; A (I)
  %t46 = icmp eq ptr %a.elt.44, null
  br i1 %t46, label %L256, label %L257, !prof !0
L256:
  br label %L249  ; access check (null dereference)
L257:
  %t47 = call i8 @sparrow__postgres__is_connected_s2166706520(ptr %a.elt.44)
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_merge258
Landthen_merge258:
  br label %Landthen_done252
Landthen_done252:
  %t49 = phi i1 [ false, %Landthen_check253 ], [ %t48, %Landthen_merge258 ]
  %t50 = zext i1 %t49 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t50
}


; ============================================================
; PROCEDURE Start
  ; [note_routes.adb:140:4]
; ============================================================
define void @note_routes__start_s4156967407({ptr, ptr} %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %issuer_s15431 = alloca {ptr, ptr}
  %database_s15432 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %setup_s15433 = alloca [643 x i8], align 8  ; record type
  %t56 = alloca [512 x i8]  ; array aggregate
  %now_s15434 = alloca i64
  %t105 = alloca i32  ; finalization cursor
  %t107 = alloca ptr
  %t112 = alloca ptr  ; anonymous object
  store ptr null, ptr %t112
  %t115 = alloca ptr
  %t127 = alloca ptr
  %t137 = alloca ptr
  %t145 = alloca i32  ; finalization cursor
  %t147 = alloca ptr
  %t152 = alloca ptr  ; anonymous object
  store ptr null, ptr %t152
  %t155 = alloca ptr
  %t167 = alloca ptr
  %t176 = alloca ptr
  %t190 = alloca i64  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L260, label %L259, !prof !1  ; stack extent probe
L259:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L260
L260:
  store {ptr, ptr} %p0, ptr %issuer_s15431
  store {ptr, ptr} %p1, ptr %database_s15432
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [note_routes.adb:141:7]
  ; VAR Setup : ptr
  %t7 = getelementptr i8, ptr %setup_s15433, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 643, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %setup_s15433, i64 0
  %t10 = getelementptr i8, ptr %t8, i64 0  ; Handle default
  store i64 0, ptr %t10
  %t11 = add i32 0, 0
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L262, label %L261, !prof !1
L261:
  br label %L263
L263:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L262:
  %t18 = getelementptr i8, ptr %t8, i64 66  ; Field_Count default
  store i32 %t11, ptr %t18
  %t19 = add i32 0, 1
  %t22 = icmp sge i32 %t19, 1
  %t23 = icmp sle i32 %t19, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L265, label %L264, !prof !1
L264:
  br label %L263  ; bound check
L265:
  %t25 = getelementptr i8, ptr %t8, i64 70  ; Array_Start default
  store i32 %t19, ptr %t25
  %t26 = add i32 0, 0
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L267, label %L266, !prof !1
L266:
  br label %L263  ; bound check
L267:
  %t32 = getelementptr i8, ptr %t8, i64 74  ; Parameters_Missing default
  store i32 %t26, ptr %t32
  %t33 = add i32 0, 0
  %t36 = icmp sge i32 %t33, 0
  %t37 = icmp sle i32 %t33, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L269, label %L268, !prof !1
L268:
  br label %L263  ; bound check
L269:
  %t39 = getelementptr i8, ptr %t8, i64 94  ; Bound_Count default
  store i32 %t33, ptr %t39
  %t40 = add i32 0, 0
  %t43 = icmp uge i32 %t40, 0
  %t44 = icmp sge i32 %t40, 0
  %t45 = and i1 %t44, %t43
  %t46 = icmp ule i32 %t40, 4294967295
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L271, label %L270, !prof !1
L270:
  br label %L263  ; bound check
L271:
  %t48 = getelementptr i8, ptr %t8, i64 98  ; Element_Type default
  store i32 %t40, ptr %t48
  %t49 = add i32 0, 0
  %t52 = icmp sge i32 %t49, 0
  %t53 = icmp sle i32 %t49, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L273, label %L272, !prof !1
L272:
  br label %L263  ; bound check
L273:
  %t55 = getelementptr i8, ptr %t8, i64 102  ; Elements_Missing default
  store i32 %t49, ptr %t55
  call void @llvm.memset.p0.i64(ptr %t56, i8 32, i64 512, i1 false)  ; aggregate components 0 .. 511
  %t59 = icmp ne i32 1, 1
  br i1 %t59, label %L274, label %L275, !prof !0
L274:
  br label %L263  ; record component array default does not slide
L275:
  %t60 = getelementptr i8, ptr %t8, i64 106  ; Reason default
  call void @llvm.memcpy.p0.p0.i64(ptr %t60, ptr %t56, i64 512, i1 false)  ; Reason default memcpy
  %t61 = add i32 0, 0
  %t64 = icmp sge i32 %t61, 0
  %t65 = icmp sle i32 %t61, 512
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L277, label %L276, !prof !1
L276:
  br label %L263  ; bound check
L277:
  %t67 = getelementptr i8, ptr %t8, i64 618  ; Reason_Length default
  store i32 %t61, ptr %t67
  %t68 = getelementptr i8, ptr %t8, i64 8  ; Outgoing
  %t69 = add i32 0, 0
  %t72 = icmp sge i32 %t69, 0
  %t73 = icmp sle i32 %t69, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L279, label %L278, !prof !1
L278:
  br label %L263  ; bound check
L279:
  %t75 = getelementptr i8, ptr %t68, i64 16  ; Length default
  store i32 %t69, ptr %t75
  %t77 = getelementptr i8, ptr %t68, i64 20  ; Overflowed default
  store i8 0, ptr %t77
  %t78 = getelementptr i8, ptr %t68, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t78  ; access default = null
  %t79 = getelementptr i8, ptr %t8, i64 29  ; Incoming
  %t80 = add i32 0, 0
  %t83 = icmp sge i32 %t80, 0
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L281, label %L280, !prof !1
L280:
  br label %L263  ; bound check
L281:
  %t86 = getelementptr i8, ptr %t79, i64 16  ; Length default
  store i32 %t80, ptr %t86
  %t88 = getelementptr i8, ptr %t79, i64 20  ; Overflowed default
  store i8 0, ptr %t88
  %t89 = getelementptr i8, ptr %t79, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t89  ; access default = null
  %t90 = getelementptr i8, ptr %t8, i64 50  ; Fields
  store {ptr, ptr} zeroinitializer, ptr %t90  ; access default = null
  %t91 = getelementptr i8, ptr %t8, i64 78  ; Bound_Types
  store {ptr, ptr} zeroinitializer, ptr %t91  ; access default = null
  %t94 = getelementptr i8, ptr %t8, i64 622  ; Described
  %t95 = add i32 0, 0
  %t98 = icmp sge i32 %t95, 0
  %t99 = icmp sle i32 %t95, 2147483647
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L283, label %L282, !prof !1
L282:
  br label %L263  ; bound check
L283:
  %t101 = getelementptr i8, ptr %t94, i64 16  ; Length default
  store i32 %t95, ptr %t101
  %t103 = getelementptr i8, ptr %t94, i64 20  ; Overflowed default
  store i8 0, ptr %t103
  %t104 = getelementptr i8, ptr %t94, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t104  ; access default = null
  ; [note_routes.adb:142:7]
  ; VAR Now : i64
  store i32 0, ptr %t105
  %t106 = call ptr @__ada_master_current()
  store ptr %t106, ptr %t107
  br label %L284
L286:
  %t108 = load ptr, ptr %t107
  call void @__ada_master_unwind(ptr %t108)
  br label %L285
L284:
  ; [note_routes.adb:144:7]
  ; ASSIGN Issuer_Url :=
  ; apply To_Str_Unbound (function)
  %t110 = load {ptr, ptr}, ptr %issuer_s15431
  %t111 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t110)
          to label %L288 unwind label %L287
L288:
  store ptr %t111, ptr %t112
  store i32 1, ptr %t105
  %t114 = call ptr @__ada_master_current()
  store ptr %t114, ptr %t115
  br label %L289
L291:
  %t116 = load ptr, ptr %t115
  call void @__ada_master_unwind(ptr %t116)
  br label %L290
L289:
  invoke void @sparrow__strings__str_unbound.finalize(ptr @note_routes__issuer_url)
          to label %L293 unwind label %L292
L293:
  call void @llvm.memcpy.p0.p0.i64(ptr @note_routes__issuer_url, ptr %t111, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr @note_routes__issuer_url)
          to label %L294 unwind label %L292
L294:
  br label %L295
L292:
  %t117 = landingpad { ptr, i32 }
          cleanup
  br label %L291
L290:
  store i8 1, ptr @__finalize_failed
  br label %L295
L295:
  %t118 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L296, label %L297, !prof !0
L296:
  %t120 = ptrtoint ptr @__exc.program_error to i64
  %t121 = inttoptr i64 %t120 to ptr
  store ptr %t121, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t122 = load ptr, ptr @__pending_detail
  store ptr %t122, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L286
L297:
  br label %L298
L287:
  %t123 = landingpad { ptr, i32 }
          cleanup
  br label %L286
L285:
  %t124 = call i64 @__ada_current_exception()
  %t125 = load ptr, ptr @__reported_detail
  %t126 = call ptr @__ada_master_current()
  store ptr %t126, ptr %t127
  br label %L299
L301:
  %t128 = load ptr, ptr %t127
  call void @__ada_master_unwind(ptr %t128)
  br label %L300
L299:
  br label %L303
L303:
  %t129 = load i32, ptr %t105
  switch i32 %t129, label %L304 [ i32 1, label %L305 ]
L305:
  store i32 0, ptr %t105
  %t130 = load ptr, ptr %t112
  %t131 = icmp ne ptr %t130, null
  br i1 %t131, label %L306, label %L303
L306:
  store ptr null, ptr %t112
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t130)
          to label %L307 unwind label %L302
L307:
  br label %L303
L302:
  %t132 = landingpad { ptr, i32 }
          cleanup
  br label %L301
L300:
  store i8 1, ptr @__finalize_failed
  br label %L303
L304:
  %t133 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t134 = icmp ne i8 %t133, 0
  br i1 %t134, label %L308, label %L309, !prof !0
L308:
  br label %L310
L310:
  %t135 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t135)  ; a Finalize propagated an exception
  unreachable
L309:
  store ptr %t125, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t124)  ; propagates after finalization
  unreachable
L298:
  %t136 = call ptr @__ada_master_current()
  store ptr %t136, ptr %t137
  br label %L311
L313:
  %t138 = load ptr, ptr %t137
  call void @__ada_master_unwind(ptr %t138)
  br label %L312
L311:
  br label %L315
L315:
  %t139 = load i32, ptr %t105
  switch i32 %t139, label %L316 [ i32 1, label %L317 ]
L317:
  store i32 0, ptr %t105
  %t140 = load ptr, ptr %t112
  %t141 = icmp ne ptr %t140, null
  br i1 %t141, label %L318, label %L315
L318:
  store ptr null, ptr %t112
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t140)
          to label %L319 unwind label %L314
L319:
  br label %L315
L314:
  %t142 = landingpad { ptr, i32 }
          cleanup
  br label %L313
L312:
  store i8 1, ptr @__finalize_failed
  br label %L315
L316:
  %t143 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t144 = icmp ne i8 %t143, 0
  br i1 %t144, label %L320, label %L321, !prof !0
L320:
  br label %L310  ; a Finalize propagated an exception
L321:
  store i32 0, ptr %t145
  %t146 = call ptr @__ada_master_current()
  store ptr %t146, ptr %t147
  br label %L322
L324:
  %t148 = load ptr, ptr %t147
  call void @__ada_master_unwind(ptr %t148)
  br label %L323
L322:
  ; [note_routes.adb:145:7]
  ; ASSIGN Database_Url :=
  ; apply To_Str_Unbound (function)
  %t150 = load {ptr, ptr}, ptr %database_s15432
  %t151 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t150)
          to label %L326 unwind label %L325
L326:
  store ptr %t151, ptr %t152
  store i32 1, ptr %t145
  %t154 = call ptr @__ada_master_current()
  store ptr %t154, ptr %t155
  br label %L327
L329:
  %t156 = load ptr, ptr %t155
  call void @__ada_master_unwind(ptr %t156)
  br label %L328
L327:
  invoke void @sparrow__strings__str_unbound.finalize(ptr @note_routes__database_url)
          to label %L331 unwind label %L330
L331:
  call void @llvm.memcpy.p0.p0.i64(ptr @note_routes__database_url, ptr %t151, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr @note_routes__database_url)
          to label %L332 unwind label %L330
L332:
  br label %L333
L330:
  %t157 = landingpad { ptr, i32 }
          cleanup
  br label %L329
L328:
  store i8 1, ptr @__finalize_failed
  br label %L333
L333:
  %t158 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t159 = icmp ne i8 %t158, 0
  br i1 %t159, label %L334, label %L335, !prof !0
L334:
  %t160 = ptrtoint ptr @__exc.program_error to i64
  %t161 = inttoptr i64 %t160 to ptr
  store ptr %t161, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t162 = load ptr, ptr @__pending_detail
  store ptr %t162, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L324
L335:
  br label %L336
L325:
  %t163 = landingpad { ptr, i32 }
          cleanup
  br label %L324
L323:
  %t164 = call i64 @__ada_current_exception()
  %t165 = load ptr, ptr @__reported_detail
  %t166 = call ptr @__ada_master_current()
  store ptr %t166, ptr %t167
  br label %L337
L339:
  %t168 = load ptr, ptr %t167
  call void @__ada_master_unwind(ptr %t168)
  br label %L338
L337:
  br label %L341
L341:
  %t169 = load i32, ptr %t145
  switch i32 %t169, label %L342 [ i32 1, label %L343 ]
L343:
  store i32 0, ptr %t145
  %t170 = load ptr, ptr %t152
  %t171 = icmp ne ptr %t170, null
  br i1 %t171, label %L344, label %L341
L344:
  store ptr null, ptr %t152
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t170)
          to label %L345 unwind label %L340
L345:
  br label %L341
L340:
  %t172 = landingpad { ptr, i32 }
          cleanup
  br label %L339
L338:
  store i8 1, ptr @__finalize_failed
  br label %L341
L342:
  %t173 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t174 = icmp ne i8 %t173, 0
  br i1 %t174, label %L346, label %L347, !prof !0
L346:
  br label %L310  ; a Finalize propagated an exception
L347:
  store ptr %t165, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t164)  ; propagates after finalization
  unreachable
L336:
  %t175 = call ptr @__ada_master_current()
  store ptr %t175, ptr %t176
  br label %L348
L350:
  %t177 = load ptr, ptr %t176
  call void @__ada_master_unwind(ptr %t177)
  br label %L349
L348:
  br label %L352
L352:
  %t178 = load i32, ptr %t145
  switch i32 %t178, label %L353 [ i32 1, label %L354 ]
L354:
  store i32 0, ptr %t145
  %t179 = load ptr, ptr %t152
  %t180 = icmp ne ptr %t179, null
  br i1 %t180, label %L355, label %L352
L355:
  store ptr null, ptr %t152
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t179)
          to label %L356 unwind label %L351
L356:
  br label %L352
L351:
  %t181 = landingpad { ptr, i32 }
          cleanup
  br label %L350
L349:
  store i8 1, ptr @__finalize_failed
  br label %L352
L353:
  %t182 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t183 = icmp ne i8 %t182, 0
  br i1 %t183, label %L357, label %L358, !prof !0
L357:
  br label %L310  ; a Finalize propagated an exception
L358:
  ; [note_routes.adb:146:7]
  ; CALL Connect
  ; apply Connect (procedure)
  %t185 = load {ptr, ptr}, ptr %database_s15432
  call void @sparrow__postgres__connect_s2398935535(ptr %setup_s15433, {ptr, ptr} %t185)
  ; [note_routes.adb:147:7]
  ; CALL Apply
  ; apply Apply (procedure)
  %t187 = load {ptr, ptr}, ptr @note_routes__steps
  call void @sparrow__postgres__migrations__apply_s3422923412(ptr %setup_s15433, {ptr, ptr} %t187)
  ; [note_routes.adb:148:7]
  ; CALL Disconnect
  ; apply Disconnect (procedure)
  call void @sparrow__postgres__disconnect_s2757904373(ptr %setup_s15433)
  ; [note_routes.adb:149:7]
  ; CALL Read_Clock
  ; apply Read_Clock (procedure)
  %t191 = load i64, ptr %now_s15434
  store i64 %t191, ptr %t190  ; copy-in
  call void @sparrow__io__process__read_clock_s2277500266(ptr %t190)
  %t192 = load i64, ptr %t190  ; copy-out
  store i64 %t192, ptr %now_s15434  ; OUT param copy-back
  ; [note_routes.adb:150:7]
  ; CALL Fetch_Keys
  ; apply Fetch_Keys (procedure)
  %t193 = load i64, ptr %now_s15434
  call void @note_routes__fetch_keys_s2277500266(i64 %t193)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Send_Error
  ; [note_routes.adb:156:4]
; ============================================================
define void @note_routes__send_error_s3479104604(ptr nonnull noalias dereferenceable(51) %p0, i16 %p1, {ptr, ptr} %p2) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %status_s15437 = alloca i16
  %message_s15438 = alloca {ptr, ptr}
  %t9 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t10 = load i64, ptr @__rt_cbnd_1
  store i64 %t10, ptr %t9
  %json_s15439 = alloca [203 x i8], align 8  ; record type
  %t20 = alloca ptr
  %t39 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L360, label %L359, !prof !1  ; stack extent probe
L359:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L360
L360:
  %response_s15436 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %status_s15437
  store {ptr, ptr} %p2, ptr %message_s15438
  ; [note_routes.adb:157:7]
  ; VAR Json : ptr
  %t7 = getelementptr i8, ptr %response_s15436, i64 23  ; field
  %t5 = getelementptr i8, ptr %t7, i64 0  ; 'Access
  %t8 = ptrtoint ptr %t5 to i64
  store i64 %t8, ptr @__rt_cbnd_1
  store i64 %t8, ptr %t9
  %t11 = getelementptr i8, ptr %json_s15439, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 203, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %json_s15439, i64 0
  %t13 = load i64, ptr %t9
  %t14 = inttoptr i64 %t13 to ptr
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L361, label %L362, !prof !0
L361:
  br label %L363
L363:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null exclusion)
  unreachable
L362:
  %t17 = getelementptr i8, ptr %t12, i64 0  ; field
  store ptr %t14, ptr %t17  ; .Into
  %t18 = getelementptr i8, ptr %t12, i64 0  ; field
  %t19 = load ptr, ptr %t18  ; .Into
  store ptr %t19, ptr %t20
  %t21 = getelementptr i8, ptr %t12, i64 0  ; Into disc bind
  %t22 = getelementptr i8, ptr %t12, i64 8  ; State
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 64
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L365, label %L364, !prof !1
L364:
  br label %L363  ; bound check
L365:
  %t29 = getelementptr i8, ptr %t22, i64 192  ; Current default
  %t30 = trunc i32 %t23 to i8
  store i8 %t30, ptr %t29
  %t32 = getelementptr i8, ptr %t22, i64 193  ; Done default
  store i8 0, ptr %t32
  %t34 = getelementptr i8, ptr %t22, i64 194  ; Sound default
  store i8 1, ptr %t34
  %t37 = getelementptr i8, ptr %t22, i64 0  ; Levels
  %t41 = icmp uge i64 0, 64
  br i1 %t41, label %L369, label %L366, !prof !5  ; -> loop.exit / loop.init
L366:
  store i64 0, ptr %t39
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L367
L367:
  %t43 = load i64, ptr %t39
  %t44 = mul i64 %t43, 3
  %t45 = getelementptr i8, ptr %t37, i64 %t44
  %t47 = getelementptr i8, ptr %t45, i64 0  ; In_Object default
  store i8 0, ptr %t47
  %t49 = getelementptr i8, ptr %t45, i64 1  ; Has_Items default
  store i8 0, ptr %t49
  %t51 = getelementptr i8, ptr %t45, i64 2  ; After_Key default
  store i8 0, ptr %t51
  br label %L368
L368:
  %t52 = add nuw i64 %t43, 1
  store i64 %t52, ptr %t39
  %t53 = icmp ult i64 %t52, 64
  br i1 %t53, label %L367, label %L369
L369:
  ; [note_routes.adb:159:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t55 = load i16, ptr %status_s15437, !range !8
  %t56 = load {ptr, ptr}, ptr @sparrow__http__application_json
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s15436, i16 %t55, {ptr, ptr} %t56)
  ; [note_routes.adb:160:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t58 = add i32 1, 0  ; static level of the master in hand
  %t59 = add i32 %t58, 1  ; the callee's activation level
  %t60 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s15439, i32 %t59, i32 %t60)
  ; [note_routes.adb:161:7]
  ; CALL Member
  ; apply Member (procedure)
  %t62 = getelementptr [5 x i8], ptr @.str14, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd14, 1
  %t65 = load {ptr, ptr}, ptr %message_s15438
  %t66 = add i32 1, 0  ; static level of the master in hand
  %t67 = add i32 %t66, 1  ; the callee's activation level
  %t68 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15439, {ptr, ptr} %fat, {ptr, ptr} %t65, i32 %t67, i32 %t68)
  ; [note_routes.adb:162:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t70 = add i32 1, 0  ; static level of the master in hand
  %t71 = add i32 %t70, 1  ; the callee's activation level
  %t72 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s15439, i32 %t71, i32 %t72)
  ret void
}


; ============================================================
; PROCEDURE Write_Note
  ; [note_routes.adb:165:4]
; ============================================================
define void @note_routes__write_note_s2447189433(ptr nonnull noalias dereferenceable(203) %p0, ptr nonnull readonly dereferenceable(39) %p1, i32 %__level, i32 %__level_p0) {
entry:
  %json_s15441.level = alloca i32  ; the actual's accessibility level
  %ss.mark = alloca { ptr, i64, i64 }
  %t46 = alloca i192, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L371, label %L370, !prof !1  ; stack extent probe
L370:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L371
L371:
  store i32 %__level_p0, ptr %json_s15441.level  ; the level the caller passed
  %json_s15441 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %row_s15442 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [note_routes.adb:167:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t8 = add i32 %__level, 0  ; the master in hand
  %t9 = add i32 %t8, 1  ; the callee's activation level
  %t10 = load i32, ptr %json_s15441.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s15441, i32 %t9, i32 %t10)
  ; [note_routes.adb:168:7]
  ; CALL Member
  ; apply Member (procedure)
  %t12 = getelementptr [2 x i8], ptr @.str15, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd15, 1
  ; apply Integer_Value (function)
  %t16 = getelementptr [2 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd16, 1
  %t19 = call i64 @sparrow__postgres__queries__integer_value_s3334482334(ptr %row_s15442, {ptr, ptr} %fat.18)
  %t20 = add i32 %__level, 0  ; the master in hand
  %t21 = add i32 %t20, 1  ; the callee's activation level
  %t22 = load i32, ptr %json_s15441.level  ; the level it carries
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s15441, {ptr, ptr} %fat, i64 %t19, i32 %t21, i32 %t22)
  ; [note_routes.adb:169:7]
  ; CALL Member
  ; apply Member (procedure)
  %t24 = getelementptr [4 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr @.bnd17, 1
  ; apply Text (function)
  %t28 = getelementptr [4 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr @.bnd18, 1
  %t31 = call {ptr, ptr} @sparrow__postgres__queries__text_s4014048983(ptr %row_s15442, {ptr, ptr} %fat.30)
  %t32 = add i32 %__level, 0  ; the master in hand
  %t33 = add i32 %t32, 1  ; the callee's activation level
  %t34 = load i32, ptr %json_s15441.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15441, {ptr, ptr} %fat.26, {ptr, ptr} %t31, i32 %t33, i32 %t34)
  ; [note_routes.adb:170:7]
  ; CALL Member
  ; apply Member (procedure)
  %t36 = getelementptr [7 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.37 = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat.38 = insertvalue {ptr, ptr} %fat.data.37, ptr @.bnd19, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Rfc3339 (function)
  ; apply To_Microseconds (function)
  ; apply Unix_Seconds (type conversion)
  ; apply Integer_Value (function)
  %t40 = getelementptr [7 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.41 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.42 = insertvalue {ptr, ptr} %fat.data.41, ptr @.bnd20, 1
  %t43 = call i64 @sparrow__postgres__queries__integer_value_s3334482334(ptr %row_s15442, {ptr, ptr} %fat.42)
  ; bound check omitted: the operands confine the value to Unix_Seconds
  %t44 = call i64 @sparrow__times__to_microseconds_s2798457269(i64 %t43)
  %t45 = call i192 @sparrow__times__rfc3339_s3411323312(i64 %t44)
  store i192 %t45, ptr %t46, align 8
  %fat.data.47 = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat.48 = insertvalue {ptr, ptr} %fat.data.47, ptr @.bnd21, 1
  %t49 = add i32 %__level, 0  ; the master in hand
  %t50 = add i32 %t49, 1  ; the callee's activation level
  %t51 = load i32, ptr %json_s15441.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15441, {ptr, ptr} %fat.38, {ptr, ptr} %fat.48, i32 %t50, i32 %t51)
  ; [note_routes.adb:171:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t53 = add i32 %__level, 0  ; the master in hand
  %t54 = add i32 %t53, 1  ; the callee's activation level
  %t55 = load i32, ptr %json_s15441.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s15441, i32 %t54, i32 %t55)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Send_Note
  ; [note_routes.adb:175:4]
; ============================================================
define void @note_routes__send_note_s2228705186(ptr nonnull noalias dereferenceable(51) %p0, ptr %p1, ptr nonnull readonly dereferenceable(27) %p2, i16 %p3) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %db_s15445 = alloca ptr
  %status_s15447 = alloca i16
  %t9 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_2
  %t10 = load i64, ptr @__rt_cbnd_2
  store i64 %t10, ptr %t9
  %json_s15448 = alloca [203 x i8], align 8  ; record type
  %t20 = alloca ptr
  %t39 = alloca i64  ; element index
  %found_s15449 = alloca i8, align 4
  %row__denoted_s15450 = alloca ptr  ; what the loop parameter denotes
  %t60 = alloca i312, align 8  ; the result came back as a value
  %t61 = alloca [39 x i8], align 8  ; the cursor
  %t63 = alloca i312, align 8  ; the result came back as a value
  %t78 = alloca i312, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L373, label %L372, !prof !1  ; stack extent probe
L372:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L373
L373:
  %response_s15444 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store ptr %p1, ptr %db_s15445
  %result_s15446 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store i16 %p3, ptr %status_s15447
  ; [note_routes.adb:178:7]
  ; VAR Json : ptr
  %t7 = getelementptr i8, ptr %response_s15444, i64 23  ; field
  %t5 = getelementptr i8, ptr %t7, i64 0  ; 'Access
  %t8 = ptrtoint ptr %t5 to i64
  store i64 %t8, ptr @__rt_cbnd_2
  store i64 %t8, ptr %t9
  %t11 = getelementptr i8, ptr %json_s15448, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 203, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %json_s15448, i64 0
  %t13 = load i64, ptr %t9
  %t14 = inttoptr i64 %t13 to ptr
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L374, label %L375, !prof !0
L374:
  br label %L376
L376:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null exclusion)
  unreachable
L375:
  %t17 = getelementptr i8, ptr %t12, i64 0  ; field
  store ptr %t14, ptr %t17  ; .Into
  %t18 = getelementptr i8, ptr %t12, i64 0  ; field
  %t19 = load ptr, ptr %t18  ; .Into
  store ptr %t19, ptr %t20
  %t21 = getelementptr i8, ptr %t12, i64 0  ; Into disc bind
  %t22 = getelementptr i8, ptr %t12, i64 8  ; State
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 64
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L378, label %L377, !prof !1
L377:
  br label %L376  ; bound check
L378:
  %t29 = getelementptr i8, ptr %t22, i64 192  ; Current default
  %t30 = trunc i32 %t23 to i8
  store i8 %t30, ptr %t29
  %t32 = getelementptr i8, ptr %t22, i64 193  ; Done default
  store i8 0, ptr %t32
  %t34 = getelementptr i8, ptr %t22, i64 194  ; Sound default
  store i8 1, ptr %t34
  %t37 = getelementptr i8, ptr %t22, i64 0  ; Levels
  %t41 = icmp uge i64 0, 64
  br i1 %t41, label %L382, label %L379, !prof !5  ; -> loop.exit / loop.init
L379:
  store i64 0, ptr %t39
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L380
L380:
  %t43 = load i64, ptr %t39
  %t44 = mul i64 %t43, 3
  %t45 = getelementptr i8, ptr %t37, i64 %t44
  %t47 = getelementptr i8, ptr %t45, i64 0  ; In_Object default
  store i8 0, ptr %t47
  %t49 = getelementptr i8, ptr %t45, i64 1  ; Has_Items default
  store i8 0, ptr %t49
  %t51 = getelementptr i8, ptr %t45, i64 2  ; After_Key default
  store i8 0, ptr %t51
  br label %L381
L381:
  %t52 = add nuw i64 %t43, 1
  store i64 %t52, ptr %t39
  %t53 = icmp ult i64 %t52, 64
  br i1 %t53, label %L380, label %L382
L382:
  ; [note_routes.adb:179:7]
  ; VAR Found : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %found_s15449
  ; [note_routes.adb:181:7]
  ; FOR Row IN  ... LOOP
  ; -- where the loop parameter Row is
  ; -- the domain, evaluated once
  ; apply Rows (function)
  %t55 = load ptr, ptr %db_s15445
  %t57 = icmp eq ptr %t55, null
  br i1 %t57, label %L383, label %L384, !prof !0
L383:
  br label %L376  ; access check (null dereference)
L384:
  %t59 = call i312 @sparrow__postgres__queries__rows_s2600542902(ptr %t55, ptr %result_s15446)
  store i312 %t59, ptr %t60, align 8
  ; -- the first cursor
  %t62 = call i312 @sparrow__postgres__queries__first_s2790885211(ptr %t60)
  store i312 %t62, ptr %t63, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t61, ptr %t63, i64 39, i1 false)  ; the cursor
  %iteration.mark.64 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L385
  ; -- loop header (L385): has the cursor an element?
L385:
  %t65 = call i8 @sparrow__postgres__queries__has_element_s3657078450(ptr %t61)
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L386, label %L388  ; Has_Element -> body/exit
L386:
  ; -- what the loop parameter denotes in this iteration
  store ptr %t61, ptr %row__denoted_s15450  ; what the loop parameter denotes
  ; [note_routes.adb:182:10]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t68 = load i16, ptr %status_s15447, !range !8
  %t69 = load {ptr, ptr}, ptr @sparrow__http__application_json
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s15444, i16 %t68, {ptr, ptr} %t69)
  ; [note_routes.adb:183:10]
  ; CALL Write_Note
  ; apply Write_Note (procedure)
  %t71 = load ptr, ptr %row__denoted_s15450  ; renamed address
  %t72 = add i32 1, 0  ; static level of the master in hand
  %t73 = add i32 %t72, 1  ; the callee's activation level
  %t74 = add i32 1, 0  ; static level
  call void @note_routes__write_note_s2447189433(ptr %json_s15448, ptr %t71, i32 %t73, i32 %t74)
  ; [note_routes.adb:184:10]
  ; ASSIGN Found :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %found_s15449  ; assignment
  br label %L387
L387:
  ; -- the next cursor
  %t77 = call i312 @sparrow__postgres__queries__next_s2283590239(ptr %t60, ptr %t61)
  store i312 %t77, ptr %t78, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t61, ptr %t78, i64 39, i1 false)  ; the cursor
  ; -- back to loop header
  br label %L385
  ; -- END LOOP (L388)
L388:
  ; [note_routes.adb:186:7]
  ; IF statement
  ; -- evaluate condition
  %t79 = load i8, ptr %found_s15449, !range !9
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br i1 %t83, label %L390, label %L391  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L390:
  ; [note_routes.adb:187:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t86 = getelementptr [12 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  call void @note_routes__send_error_s3479104604(ptr %response_s15444, i16 404, {ptr, ptr} %fat)
  br label %L389
L391:
  br label %L389
  ; -- END IF
L389:
  ret void
}

  ; [note_routes.adb:195:4]
  ; CONST Refetch_After : i64
@note_routes__refetch_after = linkonce_odr constant i64 10

; ============================================================
; FUNCTION Caller
  ; [note_routes.adb:198:4]
; ============================================================
define {ptr, ptr} @note_routes__caller_s4143826191(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %token_s15456 = alloca {ptr, ptr}
  %now_s15457 = alloca i64
  %claims_s15458 = alloca [2081 x i8], align 8  ; record type
  %t60 = alloca i32
  %t63 = alloca i32
  %t97 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %valid_s15459 = alloca i8, align 4
  %t228 = alloca i32  ; finalization cursor
  %t230 = alloca ptr
  %t254 = alloca i32  ; finalization cursor
  %t256 = alloca ptr
  %t266 = alloca ptr
  %t270 = alloca ptr  ; anonymous object
  store ptr null, ptr %t270
  %t287 = alloca ptr
  %t304 = alloca ptr
  %t321 = alloca ptr
  %t335 = alloca ptr
  %t346 = alloca i32  ; finalization cursor
  %t348 = alloca ptr
  %t358 = alloca ptr
  %t362 = alloca ptr  ; anonymous object
  store ptr null, ptr %t362
  %t367 = alloca i8  ; copy-in/copy-out temp
  %t398 = alloca ptr
  %t412 = alloca ptr
  %t483 = alloca i1  ; whether the elements agree
  %t533 = alloca i1  ; whether the elements agree
  %t624 = alloca ptr
  %t670 = alloca ptr
  %t685 = alloca ptr
  %t695 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L393, label %L392, !prof !1  ; stack extent probe
L392:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L393
L393:
  %request_s15454 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15455 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L394
L396:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L395
L394:
  ; [note_routes.adb:199:7]
  ; CONST Token : {ptr, ptr}
  ; apply Bearer_Token (function)
  ; apply Header (function)
  %t10 = getelementptr [13 x i8], ptr @.str22, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd23, 1
  %t13 = invoke {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s15454, {ptr, ptr} %fat)
          to label %L398 unwind label %L397
L398:
  %t14 = invoke {ptr, ptr} @sparrow__jwt__bearer_token_s2511072277({ptr, ptr} %t13)
          to label %L399 unwind label %L397
L399:
  store {ptr, ptr} %t14, ptr %token_s15456  ; the object IS the result
  ; [note_routes.adb:200:7]
  ; CONST Now : i64
  ; apply Now (function)
  %t16 = invoke i64 @sparrow__http__requests__now_s2724145426(ptr %request_s15454)
          to label %L400 unwind label %L397
L400:
  ; bound check omitted: the operands confine the value to Unix_Seconds
  store i64 %t16, ptr %now_s15457
  ; [note_routes.adb:201:7]
  ; VAR Claims : ptr
  %t17 = getelementptr i8, ptr %claims_s15458, i64 0
  call void @llvm.memset.p0.i64(ptr %t17, i8 0, i64 2081, i1 false)  ; cleared
  %t18 = getelementptr i8, ptr %claims_s15458, i64 0
  %t22 = icmp sge i32 32, 1
  %t23 = icmp sle i32 32, 1048576
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L402, label %L401, !prof !1
L401:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  %t26 = inttoptr i64 %t25 to ptr
  store ptr %t26, ptr @__current_exception  ; bound check
  %t27 = load ptr, ptr @__pending_detail
  store ptr %t27, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L402:
  %t28 = getelementptr i8, ptr %t18, i64 0  ; field
  store i32 32, ptr %t28  ; .Node_Capacity
  %t32 = icmp sge i32 2048, 1
  %t33 = icmp sle i32 2048, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L404, label %L403, !prof !1
L403:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  %t36 = inttoptr i64 %t35 to ptr
  store ptr %t36, ptr @__current_exception  ; bound check
  %t37 = load ptr, ptr @__pending_detail
  store ptr %t37, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L404:
  %t38 = getelementptr i8, ptr %t18, i64 4  ; field
  store i32 2048, ptr %t38  ; .Text_Capacity
  %t41 = icmp sgt i32 1, 2048
  br i1 %t41, label %L405, label %L406
L406:
  %t44 = icmp sge i32 1, 1
  %t45 = icmp sle i32 1, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L408, label %L407, !prof !1
L407:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; bound check
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L408:
  %t52 = icmp sge i32 2048, 1
  %t53 = icmp sle i32 2048, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L410, label %L409, !prof !1
L409:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  %t56 = inttoptr i64 %t55 to ptr
  store ptr %t56, ptr @__current_exception  ; bound check
  %t57 = load ptr, ptr @__pending_detail
  store ptr %t57, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L410:
  br label %L405
L405:
  %t58 = getelementptr i8, ptr %t18, i64 0  ; field
  %t59 = load i32, ptr %t58  ; .Node_Capacity
  store i32 %t59, ptr %t60
  %t61 = getelementptr i8, ptr %t18, i64 4  ; field
  %t62 = load i32, ptr %t61  ; .Text_Capacity
  store i32 %t62, ptr %t63
  %t64 = getelementptr i8, ptr %t18, i64 0  ; Node_Capacity disc bind
  %t65 = getelementptr i8, ptr %t18, i64 4  ; Text_Capacity disc bind
  %t66 = add i32 0, 0
  %t69 = icmp sge i32 %t66, 0
  %t70 = icmp sle i32 %t66, 1048576
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L412, label %L411, !prof !1
L411:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  %t73 = inttoptr i64 %t72 to ptr
  store ptr %t73, ptr @__current_exception  ; bound check
  %t74 = load ptr, ptr @__pending_detail
  store ptr %t74, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L412:
  %t75 = getelementptr i8, ptr %t18, i64 24  ; Node_Total default
  store i32 %t66, ptr %t75
  %t77 = load i32, ptr %t63
  %t78 = sext i32 1 to i64
  %t79 = sext i32 %t77 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = mul i64 %t83, 1
  %t85 = icmp slt i64 %t84, 0
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = icmp ugt i64 %t86, 2147483647
  br i1 %t87, label %L413, label %L414, !prof !0
L413:
  %t88 = ptrtoint ptr @__exc.storage_error to i64
  %t89 = inttoptr i64 %t88 to ptr
  store ptr %t89, ptr @__current_exception  ; aggregate size exceeds INTEGER range
  %t90 = load ptr, ptr @__pending_detail
  store ptr %t90, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L414:
  %stack.now.91 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.92 = ptrtoint ptr %stack.now.91 to i64
  %frame.reaches = sub i64 %stack.now.addr.92, %t86  ; where this frame reaches
  %stack.floor.94 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.95 = icmp ugt i64 %frame.reaches, %stack.floor.94
  br i1 %stack.fits.95, label %L416, label %L415, !prof !1  ; stack extent probe
L415:
  invoke void @__ada_stack_check(i64 %t86)  ; storage exhaustion check
          to label %L417 unwind label %L397
L417:
  br label %L416
L416:
  %t96 = alloca i8, i64 %t86, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t96)
  %t98 = icmp sgt i32 1, %t77
  br i1 %t98, label %L421, label %L418, !prof !5  ; -> loop.exit / loop.init
L418:
  store i32 1, ptr %t97
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L419
L419:
  %t100 = load i32, ptr %t97
  %t101 = sub i32 %t100, 1
  %t102 = add i8 0, 32
  %t105 = zext i8 %t102 to i32
  %t106 = icmp sge i32 %t105, 0
  %t107 = icmp sle i32 %t105, 255
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L423, label %L422, !prof !1
L422:
  %t109 = ptrtoint ptr @__exc.constraint_error to i64
  %t110 = inttoptr i64 %t109 to ptr
  store ptr %t110, ptr @__current_exception  ; bound check
  %t111 = load ptr, ptr @__pending_detail
  store ptr %t111, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L423:
  %t112 = getelementptr i8, ptr %t96, i32 %t101
  store i8 %t102, ptr %t112
  br label %L420
L420:
  %t113 = icmp eq i32 %t100, %t77
  br i1 %t113, label %L421, label %L424  ; -> loop.exit / loop.inc
L424:
  %t114 = add nsw i32 %t100, 1
  store i32 %t114, ptr %t97
  br label %L419
L421:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t77, ptr %a1.last.addr
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t96, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr %a.bounds.slot, 1
  %t122 = icmp ne i32 1, 1
  br i1 %t122, label %L425, label %L426, !prof !0
L425:
  %t123 = ptrtoint ptr @__exc.constraint_error to i64
  %t124 = inttoptr i64 %t123 to ptr
  store ptr %t124, ptr @__current_exception  ; record component array default does not slide
  %t125 = load ptr, ptr @__pending_detail
  store ptr %t125, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L426:
  %t126 = getelementptr i8, ptr %t18, i64 28  ; Text default
  %a.data = extractvalue {ptr, ptr} %fat.119, 0
  %a.bounds = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.129
  %a1.last.addr.131 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.131
  %t133 = sext i32 %a1.first to i64
  %t134 = sext i32 %a1.last to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  call void @llvm.memcpy.p0.p0.i64(ptr %t126, ptr %a.data, i64 %t138, i1 false)
  %t139 = add i32 0, 0
  %t142 = icmp sge i32 %t139, 0
  %t143 = icmp sle i32 %t139, 2147483647
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L428, label %L427, !prof !1
L427:
  %t145 = ptrtoint ptr @__exc.constraint_error to i64
  %t146 = inttoptr i64 %t145 to ptr
  store ptr %t146, ptr @__current_exception  ; bound check
  %t147 = load ptr, ptr @__pending_detail
  store ptr %t147, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L428:
  %t148 = getelementptr i8, ptr %t18, i64 0
  %t149 = load i32, ptr %t148  ; instance discriminant
  %t150 = sext i32 %t149 to i64
  %t151 = getelementptr i8, ptr %t18, i64 4
  %t152 = load i32, ptr %t151  ; instance discriminant
  %t153 = sext i32 %t152 to i64
  %t156 = add i64 0, 4
  %t158 = add i64 %t156, 4
  %t160 = add i64 %t158, 16
  %t162 = add i64 %t160, 4
  %t165 = sext i64 1 to i128
  %t166 = sext i64 %t153 to i128
  %t167 = sub i128 %t166, %t165
  %t168 = add i128 %t167, 1
  %t169 = icmp sgt i128 %t165, %t166
  %t170 = select i1 %t169, i128 0, i128 %t168
  %t171 = trunc i128 %t170 to i64
  %t172 = mul i64 1, %t171
  %t173 = add i64 %t162, %t172
  %t174 = getelementptr i8, ptr %t18, i64 %t173  ; Text_Length rt default
  store i32 %t139, ptr %t174
  %t176 = getelementptr i8, ptr %t18, i64 0
  %t177 = load i32, ptr %t176  ; instance discriminant
  %t178 = sext i32 %t177 to i64
  %t179 = getelementptr i8, ptr %t18, i64 4
  %t180 = load i32, ptr %t179  ; instance discriminant
  %t181 = sext i32 %t180 to i64
  %t184 = add i64 0, 4
  %t186 = add i64 %t184, 4
  %t188 = add i64 %t186, 16
  %t190 = add i64 %t188, 4
  %t193 = sext i64 1 to i128
  %t194 = sext i64 %t181 to i128
  %t195 = sub i128 %t194, %t193
  %t196 = add i128 %t195, 1
  %t197 = icmp sgt i128 %t193, %t194
  %t198 = select i1 %t197, i128 0, i128 %t196
  %t199 = trunc i128 %t198 to i64
  %t200 = mul i64 1, %t199
  %t201 = add i64 %t190, %t200
  %t203 = add i64 %t201, 4
  %t204 = getelementptr i8, ptr %t18, i64 %t203  ; Parsed rt default
  store i8 0, ptr %t204
  %t205 = getelementptr i8, ptr %t18, i64 8  ; Nodes
  store {ptr, ptr} zeroinitializer, ptr %t205  ; access default = null
  %t207 = getelementptr i8, ptr %t18, i64 4  ; field
  %t208 = load i32, ptr %t207  ; .Text_Capacity
  %t209 = icmp sgt i32 1, %t208
  br i1 %t209, label %L429, label %L430
L430:
  %t212 = icmp sge i32 1, 1
  %t213 = icmp sle i32 1, 2147483647
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L432, label %L431, !prof !1
L431:
  %t215 = ptrtoint ptr @__exc.constraint_error to i64
  %t216 = inttoptr i64 %t215 to ptr
  store ptr %t216, ptr @__current_exception  ; bound check
  %t217 = load ptr, ptr @__pending_detail
  store ptr %t217, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L432:
  %t220 = icmp sge i32 %t208, 1
  %t221 = icmp sle i32 %t208, 2147483647
  %t222 = and i1 %t220, %t221
  br i1 %t222, label %L434, label %L433, !prof !1
L433:
  %t223 = ptrtoint ptr @__exc.constraint_error to i64
  %t224 = inttoptr i64 %t223 to ptr
  store ptr %t224, ptr @__current_exception  ; bound check
  %t225 = load ptr, ptr @__pending_detail
  store ptr %t225, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L434:
  br label %L429
L429:
  invoke void @sparrow__json__document.initialize(ptr %claims_s15458)
          to label %L435 unwind label %L397
L435:
  store i32 1, ptr %t5
  ; [note_routes.adb:202:7]
  ; VAR Valid : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s15459
  store i32 0, ptr %t228
  %t229 = call ptr @__ada_master_current()
  store ptr %t229, ptr %t230
  br label %L436
L438:
  %t231 = load ptr, ptr %t230
  call void @__ada_master_unwind(ptr %t231)
  br label %L437
L436:
  ; [note_routes.adb:204:7]
  ; IF statement
  ; -- evaluate condition
  %t233 = load {ptr, ptr}, ptr %token_s15456
  %a.bounds.234 = extractvalue {ptr, ptr} %t233, 1
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.234, i32 0
  %a1.first.236 = load i32, ptr %a1.first.addr.235
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.234, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %t239 = sext i32 %a1.first.236 to i64
  %t240 = sext i32 %a1.last.238 to i64
  %t241 = sub i64 %t240, %t239
  %t242 = add i64 %t241, 1
  %t243 = icmp sgt i64 %t239, %t240
  %t244 = select i1 %t243, i64 0, i64 %t242
  %t245 = add i32 0, 1
  %t247 = sext i32 %t245 to i64
  %t248 = sext i32 16384 to i64
  %t249 = icmp sge i64 %t244, %t247
  %t250 = icmp sle i64 %t244, %t248
  %t251 = and i1 %t249, %t250
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br i1 %t253, label %L441, label %L442  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L441:
  store i32 0, ptr %t254
  %t255 = call ptr @__ada_master_current()
  store ptr %t255, ptr %t256
  br label %L443
L445:
  %t257 = load ptr, ptr %t256
  call void @__ada_master_unwind(ptr %t257)
  br label %L444
L443:
  ; [note_routes.adb:206:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Key (function)
  %t258 = load i1, ptr @note_routes__trusted__keys_s3780942240.elab  ; access-before-elaboration flag of Keys
  br i1 %t258, label %L449, label %L448, !prof !1
L448:
  %t259 = ptrtoint ptr @__exc.program_error to i64
  %t260 = inttoptr i64 %t259 to ptr
  store ptr %t260, ptr @__current_exception  ; subprogram body not yet elaborated
  %t261 = load ptr, ptr @__pending_detail
  store ptr %t261, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L445
L449:
  %t263 = add i32 0, 0  ; static level
  %t264 = getelementptr i8, ptr @note_routes__trusted, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t263, ptr %t264 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr @note_routes__trusted)
  %t265 = call ptr @__ada_master_current()
  store ptr %t265, ptr %t266
  br label %L451
L453:
  %t267 = load ptr, ptr %t266
  call void @__ada_master_unwind(ptr %t267)
  br label %L452
L451:
  %t268 = invoke ptr @note_routes__trusted__keys_s3780942240(ptr @note_routes__trusted)
          to label %L455 unwind label %L454
L455:
  call void @__ada_prot_unlock_shared(ptr @note_routes__trusted)
  br label %L450
L454:
  %t269 = landingpad { ptr, i32 }
          cleanup
  br label %L453
L452:
  call void @__ada_prot_unlock_shared(ptr @note_routes__trusted)
  br label %L445  ; reraise into the enclosing frame
L450:
  store ptr %t268, ptr %t270
  store i32 1, ptr %t254
  ; apply Key_Id_Of (function)
  %t271 = load {ptr, ptr}, ptr %token_s15456
  %t272 = invoke {ptr, ptr} @sparrow__jwt__key_sets__key_id_of_s2511072277({ptr, ptr} %t271)
          to label %L456 unwind label %L446
L456:
  %t273 = invoke i8 @sparrow__jwt__key_sets__has_key_s2508671827(ptr %t268, {ptr, ptr} %t272)
          to label %L457 unwind label %L446
L457:
  %t275 = icmp ne i8 %t273, 0
  %t276 = xor i1 %t275, 1
  %t274 = zext i1 %t276 to i8
  %t277 = icmp ne i8 %t274, 0
  br label %Landthen_check460
Landthen_check460:
  br i1 %t277, label %Landthen_right458, label %Landthen_done459
Landthen_right458:
  %t278 = load i64, ptr %now_s15457
  %t279 = load i1, ptr @note_routes__trusted__fetched_s3240360202.elab  ; access-before-elaboration flag of Fetched
  br i1 %t279, label %L462, label %L461, !prof !1
L461:
  %t280 = ptrtoint ptr @__exc.program_error to i64
  %t281 = inttoptr i64 %t280 to ptr
  store ptr %t281, ptr @__current_exception  ; subprogram body not yet elaborated
  %t282 = load ptr, ptr @__pending_detail
  store ptr %t282, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L445
L462:
  %t284 = add i32 0, 0  ; static level
  %t285 = getelementptr i8, ptr @note_routes__trusted, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t284, ptr %t285 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr @note_routes__trusted)
  %t286 = call ptr @__ada_master_current()
  store ptr %t286, ptr %t287
  br label %L464
L466:
  %t288 = load ptr, ptr %t287
  call void @__ada_master_unwind(ptr %t288)
  br label %L465
L464:
  %t289 = call i64 @note_routes__trusted__fetched_s3240360202(ptr @note_routes__trusted)
  call void @__ada_prot_unlock_shared(ptr @note_routes__trusted)
  br label %L463
L465:
  call void @__ada_prot_unlock_shared(ptr @note_routes__trusted)
  br label %L445  ; reraise into the enclosing frame
L463:
  %t291 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t278, i64 %t289)
  %t292 = extractvalue {i64, i1} %t291, 0
  %t293 = extractvalue {i64, i1} %t291, 1
  br i1 %t293, label %L468, label %L469, !prof !0
L468:
  %t294 = ptrtoint ptr @__exc.constraint_error to i64
  %t295 = inttoptr i64 %t294 to ptr
  store ptr %t295, ptr @__current_exception  ; arithmetic overflow
  %t296 = load ptr, ptr @__pending_detail
  store ptr %t296, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L445
L469:
  %t298 = icmp sge i64 %t292, 10
  %t299 = zext i1 %t298 to i8
  %t300 = icmp ne i8 %t299, 0
  br label %Landthen_merge470
Landthen_merge470:
  br label %Landthen_done459
Landthen_done459:
  %t301 = phi i1 [ false, %Landthen_check460 ], [ %t300, %Landthen_merge470 ]
  %t302 = zext i1 %t301 to i8
  %t303 = call ptr @__ada_master_current()
  store ptr %t303, ptr %t304
  br label %L471
L473:
  %t305 = load ptr, ptr %t304
  call void @__ada_master_unwind(ptr %t305)
  br label %L472
L471:
  br label %L475
L475:
  %t306 = load i32, ptr %t254
  switch i32 %t306, label %L476 [ i32 1, label %L477 ]
L477:
  store i32 0, ptr %t254
  %t307 = load ptr, ptr %t270
  %t308 = icmp ne ptr %t307, null
  br i1 %t308, label %L478, label %L475
L478:
  store ptr null, ptr %t270
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %t307)
          to label %L479 unwind label %L474
L479:
  br label %L475
L474:
  %t309 = landingpad { ptr, i32 }
          cleanup
  br label %L473
L472:
  store i8 1, ptr @__finalize_failed
  br label %L475
L476:
  %t310 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t311 = icmp ne i8 %t310, 0
  br i1 %t311, label %L480, label %L481, !prof !0
L480:
  %t312 = ptrtoint ptr @__exc.program_error to i64
  %t313 = inttoptr i64 %t312 to ptr
  store ptr %t313, ptr @__current_exception  ; a Finalize propagated an exception
  %t314 = load ptr, ptr @__pending_detail
  store ptr %t314, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L445
L481:
  %t315 = icmp ne i8 %t302, 0
  br i1 %t315, label %L482, label %L483  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L482:
  ; [note_routes.adb:207:13]
  ; CALL Fetch_Keys
  ; apply Fetch_Keys (procedure)
  %t316 = load i64, ptr %now_s15457
  invoke void @note_routes__fetch_keys_s2277500266(i64 %t316)
          to label %L484 unwind label %L446
L484:
  br label %L447
L483:
  br label %L447
  ; -- END IF
L447:
  br label %L485
L446:
  %t317 = landingpad { ptr, i32 }
          cleanup
  br label %L445
L444:
  %t318 = call i64 @__ada_current_exception()
  %t319 = load ptr, ptr @__reported_detail
  %t320 = call ptr @__ada_master_current()
  store ptr %t320, ptr %t321
  br label %L486
L488:
  %t322 = load ptr, ptr %t321
  call void @__ada_master_unwind(ptr %t322)
  br label %L487
L486:
  br label %L490
L490:
  %t323 = load i32, ptr %t254
  switch i32 %t323, label %L491 [ i32 1, label %L492 ]
L492:
  store i32 0, ptr %t254
  %t324 = load ptr, ptr %t270
  %t325 = icmp ne ptr %t324, null
  br i1 %t325, label %L493, label %L490
L493:
  store ptr null, ptr %t270
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %t324)
          to label %L494 unwind label %L489
L494:
  br label %L490
L489:
  %t326 = landingpad { ptr, i32 }
          cleanup
  br label %L488
L487:
  store i8 1, ptr @__finalize_failed
  br label %L490
L491:
  %t327 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t328 = icmp ne i8 %t327, 0
  br i1 %t328, label %L495, label %L496, !prof !0
L495:
  %t329 = ptrtoint ptr @__exc.program_error to i64
  %t330 = inttoptr i64 %t329 to ptr
  store ptr %t330, ptr @__current_exception  ; a Finalize propagated an exception
  %t331 = load ptr, ptr @__pending_detail
  store ptr %t331, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L438
L496:
  store ptr %t319, ptr @__pending_detail  ; its message goes on too
  %t332 = inttoptr i64 %t318 to ptr
  store ptr %t332, ptr @__current_exception  ; propagates after finalization
  %t333 = load ptr, ptr @__pending_detail
  store ptr %t333, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L438
L485:
  %t334 = call ptr @__ada_master_current()
  store ptr %t334, ptr %t335
  br label %L497
L499:
  %t336 = load ptr, ptr %t335
  call void @__ada_master_unwind(ptr %t336)
  br label %L498
L497:
  br label %L501
L501:
  %t337 = load i32, ptr %t254
  switch i32 %t337, label %L502 [ i32 1, label %L503 ]
L503:
  store i32 0, ptr %t254
  %t338 = load ptr, ptr %t270
  %t339 = icmp ne ptr %t338, null
  br i1 %t339, label %L504, label %L501
L504:
  store ptr null, ptr %t270
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %t338)
          to label %L505 unwind label %L500
L505:
  br label %L501
L500:
  %t340 = landingpad { ptr, i32 }
          cleanup
  br label %L499
L498:
  store i8 1, ptr @__finalize_failed
  br label %L501
L502:
  %t341 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t342 = icmp ne i8 %t341, 0
  br i1 %t342, label %L506, label %L507, !prof !0
L506:
  %t343 = ptrtoint ptr @__exc.program_error to i64
  %t344 = inttoptr i64 %t343 to ptr
  store ptr %t344, ptr @__current_exception  ; a Finalize propagated an exception
  %t345 = load ptr, ptr @__pending_detail
  store ptr %t345, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L438
L507:
  store i32 0, ptr %t346
  %t347 = call ptr @__ada_master_current()
  store ptr %t347, ptr %t348
  br label %L508
L510:
  %t349 = load ptr, ptr %t348
  call void @__ada_master_unwind(ptr %t349)
  br label %L509
L508:
  ; [note_routes.adb:209:10]
  ; CALL Verify
  ; apply Verify (procedure)
  %t350 = load i1, ptr @note_routes__trusted__keys_s3780942240.elab  ; access-before-elaboration flag of Keys
  br i1 %t350, label %L513, label %L512, !prof !1
L512:
  %t351 = ptrtoint ptr @__exc.program_error to i64
  %t352 = inttoptr i64 %t351 to ptr
  store ptr %t352, ptr @__current_exception  ; subprogram body not yet elaborated
  %t353 = load ptr, ptr @__pending_detail
  store ptr %t353, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L510
L513:
  %t355 = add i32 0, 0  ; static level
  %t356 = getelementptr i8, ptr @note_routes__trusted, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t355, ptr %t356 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr @note_routes__trusted)
  %t357 = call ptr @__ada_master_current()
  store ptr %t357, ptr %t358
  br label %L515
L517:
  %t359 = load ptr, ptr %t358
  call void @__ada_master_unwind(ptr %t359)
  br label %L516
L515:
  %t360 = invoke ptr @note_routes__trusted__keys_s3780942240(ptr @note_routes__trusted)
          to label %L519 unwind label %L518
L519:
  call void @__ada_prot_unlock_shared(ptr @note_routes__trusted)
  br label %L514
L518:
  %t361 = landingpad { ptr, i32 }
          cleanup
  br label %L517
L516:
  call void @__ada_prot_unlock_shared(ptr @note_routes__trusted)
  br label %L510  ; reraise into the enclosing frame
L514:
  store ptr %t360, ptr %t362
  store i32 1, ptr %t346
  %t363 = load {ptr, ptr}, ptr %token_s15456
  %t364 = load i64, ptr %now_s15457
  %t368 = load i8, ptr %valid_s15459
  store i8 %t368, ptr %t367  ; copy-in
  invoke void @sparrow__jwt__key_sets__verify_s2620633913(ptr %t360, {ptr, ptr} %t363, i64 %t364, ptr %claims_s15458, ptr %t367, i8 1)
          to label %L520 unwind label %L511
L520:
  %t371 = getelementptr i8, ptr %claims_s15458, i64 0  ; field
  %t372 = load i32, ptr %t371  ; .Node_Capacity
  %t373 = icmp eq i32 %t372, 32
  br i1 %t373, label %L522, label %L521, !prof !1
L521:
  %t374 = ptrtoint ptr @__exc.constraint_error to i64
  %t375 = inttoptr i64 %t374 to ptr
  store ptr %t375, ptr @__current_exception  ; discriminant check failed
  %t376 = load ptr, ptr @__pending_detail
  store ptr %t376, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L510
L522:
  %t378 = getelementptr i8, ptr %claims_s15458, i64 4  ; field
  %t379 = load i32, ptr %t378  ; .Text_Capacity
  %t380 = icmp eq i32 %t379, 2048
  br i1 %t380, label %L524, label %L523, !prof !1
L523:
  %t381 = ptrtoint ptr @__exc.constraint_error to i64
  %t382 = inttoptr i64 %t381 to ptr
  store ptr %t382, ptr @__current_exception  ; discriminant check failed
  %t383 = load ptr, ptr @__pending_detail
  store ptr %t383, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L510
L524:
  %t384 = load i8, ptr %t367  ; copy-out
  %t387 = sext i8 %t384 to i32
  %t388 = icmp sge i32 %t387, 0
  %t389 = icmp sle i32 %t387, 1
  %t390 = and i1 %t388, %t389
  br i1 %t390, label %L526, label %L525, !prof !1
L525:
  %t391 = ptrtoint ptr @__exc.constraint_error to i64
  %t392 = inttoptr i64 %t391 to ptr
  store ptr %t392, ptr @__current_exception  ; bound check
  %t393 = load ptr, ptr @__pending_detail
  store ptr %t393, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L510
L526:
  store i8 %t384, ptr %valid_s15459  ; OUT param copy-back
  br label %L527
L511:
  %t394 = landingpad { ptr, i32 }
          cleanup
  br label %L510
L509:
  %t395 = call i64 @__ada_current_exception()
  %t396 = load ptr, ptr @__reported_detail
  %t397 = call ptr @__ada_master_current()
  store ptr %t397, ptr %t398
  br label %L528
L530:
  %t399 = load ptr, ptr %t398
  call void @__ada_master_unwind(ptr %t399)
  br label %L529
L528:
  br label %L532
L532:
  %t400 = load i32, ptr %t346
  switch i32 %t400, label %L533 [ i32 1, label %L534 ]
L534:
  store i32 0, ptr %t346
  %t401 = load ptr, ptr %t362
  %t402 = icmp ne ptr %t401, null
  br i1 %t402, label %L535, label %L532
L535:
  store ptr null, ptr %t362
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %t401)
          to label %L536 unwind label %L531
L536:
  br label %L532
L531:
  %t403 = landingpad { ptr, i32 }
          cleanup
  br label %L530
L529:
  store i8 1, ptr @__finalize_failed
  br label %L532
L533:
  %t404 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t405 = icmp ne i8 %t404, 0
  br i1 %t405, label %L537, label %L538, !prof !0
L537:
  %t406 = ptrtoint ptr @__exc.program_error to i64
  %t407 = inttoptr i64 %t406 to ptr
  store ptr %t407, ptr @__current_exception  ; a Finalize propagated an exception
  %t408 = load ptr, ptr @__pending_detail
  store ptr %t408, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L438
L538:
  store ptr %t396, ptr @__pending_detail  ; its message goes on too
  %t409 = inttoptr i64 %t395 to ptr
  store ptr %t409, ptr @__current_exception  ; propagates after finalization
  %t410 = load ptr, ptr @__pending_detail
  store ptr %t410, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L438
L527:
  %t411 = call ptr @__ada_master_current()
  store ptr %t411, ptr %t412
  br label %L539
L541:
  %t413 = load ptr, ptr %t412
  call void @__ada_master_unwind(ptr %t413)
  br label %L540
L539:
  br label %L543
L543:
  %t414 = load i32, ptr %t346
  switch i32 %t414, label %L544 [ i32 1, label %L545 ]
L545:
  store i32 0, ptr %t346
  %t415 = load ptr, ptr %t362
  %t416 = icmp ne ptr %t415, null
  br i1 %t416, label %L546, label %L543
L546:
  store ptr null, ptr %t362
  invoke void @sparrow__jwt__key_sets__key_set.finalize(ptr %t415)
          to label %L547 unwind label %L542
L547:
  br label %L543
L542:
  %t417 = landingpad { ptr, i32 }
          cleanup
  br label %L541
L540:
  store i8 1, ptr @__finalize_failed
  br label %L543
L544:
  %t418 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t419 = icmp ne i8 %t418, 0
  br i1 %t419, label %L548, label %L549, !prof !0
L548:
  %t420 = ptrtoint ptr @__exc.program_error to i64
  %t421 = inttoptr i64 %t420 to ptr
  store ptr %t421, ptr @__current_exception  ; a Finalize propagated an exception
  %t422 = load ptr, ptr @__pending_detail
  store ptr %t422, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L438
L549:
  br label %L440
L442:
  br label %L440
  ; -- END IF
L440:
  br label %L550
L437:
  br label %L396  ; reraise into the enclosing frame
L550:
  ; [note_routes.adb:211:7]
  ; IF statement
  ; -- evaluate condition
  %t423 = load i8, ptr %valid_s15459
  %t424 = icmp ne i8 %t423, 0
  br label %Landthen_check554
Landthen_check554:
  br i1 %t424, label %Landthen_right552, label %Landthen_done553
Landthen_right552:
  ; apply Str (type conversion)
  ; apply Text (function)
  %t426 = getelementptr [3 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.427 = insertvalue {ptr, ptr} undef, ptr %t426, 0
  %fat.428 = insertvalue {ptr, ptr} %fat.data.427, ptr @.bnd24, 1
  %t429 = getelementptr [0 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.430 = insertvalue {ptr, ptr} undef, ptr %t429, 0
  %fat.431 = insertvalue {ptr, ptr} %fat.data.430, ptr @.bnd25, 1
  %t433 = invoke {ptr, ptr} @sparrow__json__text_s4063376488(ptr %claims_s15458, {ptr, ptr} %fat.428, {ptr, ptr} %fat.431, i32 1)
          to label %L555 unwind label %L397
L555:
  %a.bounds.434 = extractvalue {ptr, ptr} %t433, 1
  %a1.first.addr.435 = getelementptr inbounds i32, ptr %a.bounds.434, i32 0
  %a1.first.436 = load i32, ptr %a1.first.addr.435
  %a1.last.addr.437 = getelementptr inbounds i32, ptr %a.bounds.434, i32 1
  %a1.last.438 = load i32, ptr %a1.last.addr.437
  %t441 = icmp sle i32 %a1.first.436, %a1.last.438
  %t442 = icmp slt i32 %a1.first.436, 1
  %t443 = icmp sgt i32 %a1.first.436, 2147483647
  %t444 = or i1 %t442, %t443  ; low bound outside index subtype
  %t445 = icmp slt i32 %a1.last.438, 1
  %t446 = icmp sgt i32 %a1.last.438, 2147483647
  %t447 = or i1 %t445, %t446  ; high bound outside index subtype
  %t448 = or i1 %t444, %t447
  %t449 = and i1 %t441, %t448  ; non-null dim bound outside index subtype
  br i1 %t449, label %L556, label %L557, !prof !0
L556:
  %t450 = ptrtoint ptr @__exc.constraint_error to i64
  %t451 = inttoptr i64 %t450 to ptr
  store ptr %t451, ptr @__current_exception  ; array bound outside target index subtype
  %t452 = load ptr, ptr @__pending_detail
  store ptr %t452, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L557:
  ; apply To_Str (function)
  %t454 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr @note_routes__issuer_url)
          to label %L558 unwind label %L397
L558:
  %a.bounds.455 = extractvalue {ptr, ptr} %t433, 1
  %a1.first.addr.456 = getelementptr inbounds i32, ptr %a.bounds.455, i32 0
  %a1.first.457 = load i32, ptr %a1.first.addr.456
  %a1.last.addr.458 = getelementptr inbounds i32, ptr %a.bounds.455, i32 1
  %a1.last.459 = load i32, ptr %a1.last.addr.458
  %t460 = sext i32 %a1.first.457 to i64
  %t461 = sext i32 %a1.last.459 to i64
  %t462 = sub i64 %t461, %t460
  %t463 = add i64 %t462, 1
  %t464 = icmp sgt i64 %t460, %t461
  %t465 = select i1 %t464, i64 0, i64 %t463
  %a.bounds.466 = extractvalue {ptr, ptr} %t454, 1
  %a1.first.addr.467 = getelementptr inbounds i32, ptr %a.bounds.466, i32 0
  %a1.first.468 = load i32, ptr %a1.first.addr.467
  %a1.last.addr.469 = getelementptr inbounds i32, ptr %a.bounds.466, i32 1
  %a1.last.470 = load i32, ptr %a1.last.addr.469
  %t471 = sext i32 %a1.first.468 to i64
  %t472 = sext i32 %a1.last.470 to i64
  %t473 = sub i64 %t472, %t471
  %t474 = add i64 %t473, 1
  %t475 = icmp sgt i64 %t471, %t472
  %t476 = select i1 %t475, i64 0, i64 %t474
  %t477 = icmp eq i64 %t465, %t476
  %a.data.478 = extractvalue {ptr, ptr} %t433, 0
  %a.data.479 = extractvalue {ptr, ptr} %t454, 0
  %t480 = icmp eq i64 %t465, 0
  %t481 = icmp eq i64 %t476, 0
  %t482 = and i1 %t480, %t481
  store i1 %t477, ptr %t483
  br i1 %t477, label %L559, label %L560
L559:
  %t484 = invoke i32 @memcmp (ptr %a.data.478, ptr %a.data.479, i64 %t465)
          to label %L561 unwind label %L397
L561:
  %t485 = icmp eq i32 %t484, 0
  store i1 %t485, ptr %t483
  br label %L560
L560:
  %t486 = load i1, ptr %t483
  %t487 = or i1 %t482, %t486
  %t488 = zext i1 %t487 to i8
  %t489 = icmp ne i8 %t488, 0
  br label %Landthen_merge562
Landthen_merge562:
  br label %Landthen_done553
Landthen_done553:
  %t490 = phi i1 [ false, %Landthen_check554 ], [ %t489, %Landthen_merge562 ]
  %t491 = zext i1 %t490 to i8
  %t492 = icmp ne i8 %t491, 0
  br label %Landthen_check565
Landthen_check565:
  br i1 %t492, label %Landthen_right563, label %Landthen_done564
Landthen_right563:
  ; apply Text (function)
  %t494 = getelementptr [3 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.495 = insertvalue {ptr, ptr} undef, ptr %t494, 0
  %fat.496 = insertvalue {ptr, ptr} %fat.data.495, ptr @.bnd26, 1
  %t497 = getelementptr [0 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.498 = insertvalue {ptr, ptr} undef, ptr %t497, 0
  %fat.499 = insertvalue {ptr, ptr} %fat.data.498, ptr @.bnd27, 1
  %t501 = invoke {ptr, ptr} @sparrow__json__text_s4063376488(ptr %claims_s15458, {ptr, ptr} %fat.496, {ptr, ptr} %fat.499, i32 1)
          to label %L566 unwind label %L397
L566:
  %t502 = getelementptr [5 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.503 = insertvalue {ptr, ptr} undef, ptr %t502, 0
  %fat.504 = insertvalue {ptr, ptr} %fat.data.503, ptr @.bnd28, 1
  %a.bounds.505 = extractvalue {ptr, ptr} %t501, 1
  %a1.first.addr.506 = getelementptr inbounds i32, ptr %a.bounds.505, i32 0
  %a1.first.507 = load i32, ptr %a1.first.addr.506
  %a1.last.addr.508 = getelementptr inbounds i32, ptr %a.bounds.505, i32 1
  %a1.last.509 = load i32, ptr %a1.last.addr.508
  %t510 = sext i32 %a1.first.507 to i64
  %t511 = sext i32 %a1.last.509 to i64
  %t512 = sub i64 %t511, %t510
  %t513 = add i64 %t512, 1
  %t514 = icmp sgt i64 %t510, %t511
  %t515 = select i1 %t514, i64 0, i64 %t513
  %a.bounds.516 = extractvalue {ptr, ptr} %fat.504, 1
  %a1.first.addr.517 = getelementptr inbounds i32, ptr %a.bounds.516, i32 0
  %a1.first.518 = load i32, ptr %a1.first.addr.517
  %a1.last.addr.519 = getelementptr inbounds i32, ptr %a.bounds.516, i32 1
  %a1.last.520 = load i32, ptr %a1.last.addr.519
  %t521 = sext i32 %a1.first.518 to i64
  %t522 = sext i32 %a1.last.520 to i64
  %t523 = sub i64 %t522, %t521
  %t524 = add i64 %t523, 1
  %t525 = icmp sgt i64 %t521, %t522
  %t526 = select i1 %t525, i64 0, i64 %t524
  %t527 = icmp eq i64 %t515, %t526
  %a.data.528 = extractvalue {ptr, ptr} %t501, 0
  %a.data.529 = extractvalue {ptr, ptr} %fat.504, 0
  %t530 = icmp eq i64 %t515, 0
  %t531 = icmp eq i64 %t526, 0
  %t532 = and i1 %t530, %t531
  store i1 %t527, ptr %t533
  br i1 %t527, label %L567, label %L568
L567:
  %t534 = invoke i32 @memcmp (ptr %a.data.528, ptr %a.data.529, i64 %t515)
          to label %L569 unwind label %L397
L569:
  %t535 = icmp eq i32 %t534, 0
  store i1 %t535, ptr %t533
  br label %L568
L568:
  %t536 = load i1, ptr %t533
  %t537 = or i1 %t532, %t536
  %t538 = zext i1 %t537 to i8
  %t539 = icmp ne i8 %t538, 0
  br label %Landthen_merge570
Landthen_merge570:
  br label %Landthen_done564
Landthen_done564:
  %t540 = phi i1 [ false, %Landthen_check565 ], [ %t539, %Landthen_merge570 ]
  %t541 = zext i1 %t540 to i8
  %t542 = icmp ne i8 %t541, 0
  br label %Landthen_check573
Landthen_check573:
  br i1 %t542, label %Landthen_right571, label %Landthen_done572
Landthen_right571:
  ; apply Text (function)
  %t545 = getelementptr [3 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.546 = insertvalue {ptr, ptr} undef, ptr %t545, 0
  %fat.547 = insertvalue {ptr, ptr} %fat.data.546, ptr @.bnd29, 1
  %t548 = getelementptr [0 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.549 = insertvalue {ptr, ptr} undef, ptr %t548, 0
  %fat.550 = insertvalue {ptr, ptr} %fat.data.549, ptr @.bnd30, 1
  %t552 = invoke {ptr, ptr} @sparrow__json__text_s4063376488(ptr %claims_s15458, {ptr, ptr} %fat.547, {ptr, ptr} %fat.550, i32 1)
          to label %L574 unwind label %L397
L574:
  %a.bounds.553 = extractvalue {ptr, ptr} %t552, 1
  %a1.first.addr.554 = getelementptr inbounds i32, ptr %a.bounds.553, i32 0
  %a1.first.555 = load i32, ptr %a1.first.addr.554
  %a1.last.addr.556 = getelementptr inbounds i32, ptr %a.bounds.553, i32 1
  %a1.last.557 = load i32, ptr %a1.last.addr.556
  %t558 = sext i32 %a1.first.555 to i64
  %t559 = sext i32 %a1.last.557 to i64
  %t560 = sub i64 %t559, %t558
  %t561 = add i64 %t560, 1
  %t562 = icmp sgt i64 %t558, %t559
  %t563 = select i1 %t562, i64 0, i64 %t561
  %t564 = add i32 0, 1
  %t565 = add i32 0, 64
  %t566 = sext i32 %t564 to i64
  %t567 = sext i32 %t565 to i64
  %t568 = icmp sge i64 %t563, %t566
  %t569 = icmp sle i64 %t563, %t567
  %t570 = and i1 %t568, %t569
  %t571 = zext i1 %t570 to i8
  %t572 = icmp ne i8 %t571, 0
  br label %Landthen_merge575
Landthen_merge575:
  br label %Landthen_done572
Landthen_done572:
  %t573 = phi i1 [ false, %Landthen_check573 ], [ %t572, %Landthen_merge575 ]
  %t574 = zext i1 %t573 to i8
  %t575 = icmp ne i8 %t574, 0
  br i1 %t575, label %L576, label %L577  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L576:
  ; [note_routes.adb:214:10]
  ; RETURN from Caller
  ; apply Str (type conversion)
  ; apply Text (function)
  %t577 = getelementptr [3 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.578 = insertvalue {ptr, ptr} undef, ptr %t577, 0
  %fat.579 = insertvalue {ptr, ptr} %fat.data.578, ptr @.bnd31, 1
  %t580 = getelementptr [0 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.581 = insertvalue {ptr, ptr} undef, ptr %t580, 0
  %fat.582 = insertvalue {ptr, ptr} %fat.data.581, ptr @.bnd32, 1
  %t584 = invoke {ptr, ptr} @sparrow__json__text_s4063376488(ptr %claims_s15458, {ptr, ptr} %fat.579, {ptr, ptr} %fat.582, i32 1)
          to label %L578 unwind label %L397
L578:
  %a.bounds.585 = extractvalue {ptr, ptr} %t584, 1
  %a1.first.addr.586 = getelementptr inbounds i32, ptr %a.bounds.585, i32 0
  %a1.first.587 = load i32, ptr %a1.first.addr.586
  %a1.last.addr.588 = getelementptr inbounds i32, ptr %a.bounds.585, i32 1
  %a1.last.589 = load i32, ptr %a1.last.addr.588
  %t592 = icmp sle i32 %a1.first.587, %a1.last.589
  %t593 = icmp slt i32 %a1.first.587, 1
  %t594 = icmp sgt i32 %a1.first.587, 2147483647
  %t595 = or i1 %t593, %t594  ; low bound outside index subtype
  %t596 = icmp slt i32 %a1.last.589, 1
  %t597 = icmp sgt i32 %a1.last.589, 2147483647
  %t598 = or i1 %t596, %t597  ; high bound outside index subtype
  %t599 = or i1 %t595, %t598
  %t600 = and i1 %t592, %t599  ; non-null dim bound outside index subtype
  br i1 %t600, label %L579, label %L580, !prof !0
L579:
  %t601 = ptrtoint ptr @__exc.constraint_error to i64
  %t602 = inttoptr i64 %t601 to ptr
  store ptr %t602, ptr @__current_exception  ; array bound outside target index subtype
  %t603 = load ptr, ptr @__pending_detail
  store ptr %t603, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L580:
  %a.data.604 = extractvalue {ptr, ptr} %t584, 0
  %a.bounds.605 = extractvalue {ptr, ptr} %t584, 1
  %a1.first.addr.606 = getelementptr inbounds i32, ptr %a.bounds.605, i32 0
  %a1.first.607 = load i32, ptr %a1.first.addr.606
  %a1.last.addr.608 = getelementptr inbounds i32, ptr %a.bounds.605, i32 1
  %a1.last.609 = load i32, ptr %a1.last.addr.608
  %t610 = sext i32 %a1.first.607 to i64
  %t611 = sext i32 %a1.last.609 to i64
  %t612 = sub i64 %t611, %t610
  %t613 = add i64 %t612, 1
  %t614 = icmp sgt i64 %t610, %t611
  %t615 = select i1 %t614, i64 0, i64 %t613
  %t616 = mul i64 %t615, 1
  %a.block.bytes = add i64 %t616, 8  ; bounds and elements together
  %a.bounds.618 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L581 unwind label %L397
L581:
  %a.data.619 = getelementptr i8, ptr %a.bounds.618, i64 8
  %a.bounds.620 = extractvalue {ptr, ptr} %t584, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.618, ptr %a.bounds.620, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.619, ptr %a.data.604, i64 %t616, i1 false)
  %fat.data.621 = insertvalue {ptr, ptr} undef, ptr %a.data.619, 0
  %fat.622 = insertvalue {ptr, ptr} %fat.data.621, ptr %a.bounds.618, 1
  %t623 = call ptr @__ada_master_current()
  store ptr %t623, ptr %t624
  br label %L582
L584:
  %t625 = load ptr, ptr %t624
  call void @__ada_master_unwind(ptr %t625)
  br label %L583
L582:
  br label %L586
L586:
  %t626 = load i32, ptr %t5
  switch i32 %t626, label %L587 [ i32 1, label %L588 ]
L588:
  store i32 0, ptr %t5
  invoke void @sparrow__json__document.finalize(ptr %claims_s15458)
          to label %L589 unwind label %L585
L589:
  br label %L586
L585:
  %t629 = landingpad { ptr, i32 }
          cleanup
  br label %L584
L583:
  store i8 1, ptr @__finalize_failed
  br label %L586
L587:
  %t630 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t631 = icmp ne i8 %t630, 0
  br i1 %t631, label %L590, label %L591, !prof !0
L590:
  %t632 = ptrtoint ptr @__exc.program_error to i64
  %t633 = inttoptr i64 %t632 to ptr
  store ptr %t633, ptr @__current_exception  ; a Finalize propagated an exception
  %t634 = load ptr, ptr @__pending_detail
  store ptr %t634, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L591:
  ret {ptr, ptr} %fat.622
L577:
  br label %L551
  ; -- END IF
L551:
  ; [note_routes.adb:216:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t636 = getelementptr [16 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.637 = insertvalue {ptr, ptr} undef, ptr %t636, 0
  %fat.638 = insertvalue {ptr, ptr} %fat.data.637, ptr @.bnd33, 1
  %t639 = getelementptr [6 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.640 = insertvalue {ptr, ptr} undef, ptr %t639, 0
  %fat.641 = insertvalue {ptr, ptr} %fat.data.640, ptr @.bnd34, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s15455, {ptr, ptr} %fat.638, {ptr, ptr} %fat.641)
          to label %L592 unwind label %L397
L592:
  ; [note_routes.adb:217:7]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t644 = getelementptr [48 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.645 = insertvalue {ptr, ptr} undef, ptr %t644, 0
  %fat.646 = insertvalue {ptr, ptr} %fat.data.645, ptr @.bnd35, 1
  invoke void @note_routes__send_error_s3479104604(ptr %response_s15455, i16 401, {ptr, ptr} %fat.646)
          to label %L593 unwind label %L397
L593:
  ; [note_routes.adb:218:7]
  ; RETURN from Caller
  %t647 = getelementptr [0 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.648 = insertvalue {ptr, ptr} undef, ptr %t647, 0
  %fat.649 = insertvalue {ptr, ptr} %fat.data.648, ptr @.bnd36, 1
  %a.data.650 = extractvalue {ptr, ptr} %fat.649, 0
  %a.bounds.651 = extractvalue {ptr, ptr} %fat.649, 1
  %a1.first.addr.652 = getelementptr inbounds i32, ptr %a.bounds.651, i32 0
  %a1.first.653 = load i32, ptr %a1.first.addr.652
  %a1.last.addr.654 = getelementptr inbounds i32, ptr %a.bounds.651, i32 1
  %a1.last.655 = load i32, ptr %a1.last.addr.654
  %t656 = sext i32 %a1.first.653 to i64
  %t657 = sext i32 %a1.last.655 to i64
  %t658 = sub i64 %t657, %t656
  %t659 = add i64 %t658, 1
  %t660 = icmp sgt i64 %t656, %t657
  %t661 = select i1 %t660, i64 0, i64 %t659
  %t662 = mul i64 %t661, 1
  %a.block.bytes.663 = add i64 %t662, 8  ; bounds and elements together
  %a.bounds.664 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.663)
          to label %L594 unwind label %L397
L594:
  %a.data.665 = getelementptr i8, ptr %a.bounds.664, i64 8
  %a.bounds.666 = extractvalue {ptr, ptr} %fat.649, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.664, ptr %a.bounds.666, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.665, ptr %a.data.650, i64 %t662, i1 false)
  %fat.data.667 = insertvalue {ptr, ptr} undef, ptr %a.data.665, 0
  %fat.668 = insertvalue {ptr, ptr} %fat.data.667, ptr %a.bounds.664, 1
  %t669 = call ptr @__ada_master_current()
  store ptr %t669, ptr %t670
  br label %L595
L597:
  %t671 = load ptr, ptr %t670
  call void @__ada_master_unwind(ptr %t671)
  br label %L596
L595:
  br label %L599
L599:
  %t672 = load i32, ptr %t5
  switch i32 %t672, label %L600 [ i32 1, label %L601 ]
L601:
  store i32 0, ptr %t5
  invoke void @sparrow__json__document.finalize(ptr %claims_s15458)
          to label %L602 unwind label %L598
L602:
  br label %L599
L598:
  %t675 = landingpad { ptr, i32 }
          cleanup
  br label %L597
L596:
  store i8 1, ptr @__finalize_failed
  br label %L599
L600:
  %t676 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t677 = icmp ne i8 %t676, 0
  br i1 %t677, label %L603, label %L604, !prof !0
L603:
  %t678 = ptrtoint ptr @__exc.program_error to i64
  %t679 = inttoptr i64 %t678 to ptr
  store ptr %t679, ptr @__current_exception  ; a Finalize propagated an exception
  %t680 = load ptr, ptr @__pending_detail
  store ptr %t680, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L396
L604:
  ret {ptr, ptr} %fat.668
L397:
  %t681 = landingpad { ptr, i32 }
          cleanup
  br label %L396
L395:
  %t682 = call i64 @__ada_current_exception()
  %t683 = load ptr, ptr @__reported_detail
  %t684 = call ptr @__ada_master_current()
  store ptr %t684, ptr %t685
  br label %L606
L608:
  %t686 = load ptr, ptr %t685
  call void @__ada_master_unwind(ptr %t686)
  br label %L607
L606:
  br label %L610
L610:
  %t687 = load i32, ptr %t5
  switch i32 %t687, label %L611 [ i32 1, label %L612 ]
L612:
  store i32 0, ptr %t5
  invoke void @sparrow__json__document.finalize(ptr %claims_s15458)
          to label %L613 unwind label %L609
L613:
  br label %L610
L609:
  %t690 = landingpad { ptr, i32 }
          cleanup
  br label %L608
L607:
  store i8 1, ptr @__finalize_failed
  br label %L610
L611:
  %t691 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t692 = icmp ne i8 %t691, 0
  br i1 %t692, label %L614, label %L615, !prof !0
L614:
  br label %L616
L616:
  %t693 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t693)  ; a Finalize propagated an exception
  unreachable
L615:
  store ptr %t683, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t682)  ; propagates after finalization
  unreachable
L605:
  %t694 = call ptr @__ada_master_current()
  store ptr %t694, ptr %t695
  br label %L617
L619:
  %t696 = load ptr, ptr %t695
  call void @__ada_master_unwind(ptr %t696)
  br label %L618
L617:
  br label %L621
L621:
  %t697 = load i32, ptr %t5
  switch i32 %t697, label %L622 [ i32 1, label %L623 ]
L623:
  store i32 0, ptr %t5
  invoke void @sparrow__json__document.finalize(ptr %claims_s15458)
          to label %L624 unwind label %L620
L624:
  br label %L621
L620:
  %t700 = landingpad { ptr, i32 }
          cleanup
  br label %L619
L618:
  store i8 1, ptr @__finalize_failed
  br label %L621
L622:
  %t701 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t702 = icmp ne i8 %t701, 0
  br i1 %t702, label %L625, label %L626, !prof !0
L625:
  br label %L616  ; a Finalize propagated an exception
L626:
  br label %L616  ; missing return
}


; ============================================================
; PROCEDURE List
  ; [note_routes.adb:224:4]
; ============================================================
define void @note_routes__list_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %ss.mark = alloca { ptr, i64, i64 }
  %user_s15462 = alloca {ptr, ptr}
  %t42 = alloca i1  ; whether the elements agree
  %ss.mark.50 = alloca { ptr, i64, i64 }
  %db_s15463 = alloca ptr, align 8
  %result_s15464 = alloca [27 x i8], align 8  ; record type
  %t140 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_3
  %t141 = load i64, ptr @__rt_cbnd_3
  store i64 %t141, ptr %t140
  %json_s15465 = alloca [203 x i8], align 8  ; record type
  %t150 = alloca ptr
  %t169 = alloca i64  ; element index
  %t184 = alloca i32  ; finalization cursor
  %t186 = alloca ptr
  %t194 = alloca [42 x i8]  ; array aggregate (composite elems)
  %t216 = alloca ptr  ; anonymous object
  store ptr null, ptr %t216
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t236 = alloca ptr  ; anonymous object
  store ptr null, ptr %t236
  %t237 = alloca i64  ; anonymous element count
  %t243 = alloca ptr
  %t251 = alloca i64  ; element index
  %t265 = alloca ptr
  %t273 = alloca i64  ; element index
  %row__denoted_s15466 = alloca ptr  ; what the loop parameter denotes
  %t297 = alloca i312, align 8  ; the result came back as a value
  %t298 = alloca [39 x i8], align 8  ; the cursor
  %t300 = alloca i312, align 8  ; the result came back as a value
  %t310 = alloca i312, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L628, label %L627, !prof !1  ; stack extent probe
L627:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L628
L628:
  %request_s15460 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15461 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [note_routes.adb:225:7]
  ; CONST User : {ptr, ptr}
  ; apply Caller (function)
  %t9 = call {ptr, ptr} @note_routes__caller_s4143826191(ptr %request_s15460, ptr %response_s15461)
  store {ptr, ptr} %t9, ptr %user_s15462  ; the object IS the result
  ; [note_routes.adb:227:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %user_s15462
  %t11 = getelementptr [0 x i8], ptr @.str36, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd37, 1
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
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
  %a.bounds.25 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = icmp eq i64 %t24, %t35
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.data.38 = extractvalue {ptr, ptr} %fat, 0
  %t39 = icmp eq i64 %t24, 0
  %t40 = icmp eq i64 %t35, 0
  %t41 = and i1 %t39, %t40
  store i1 %t36, ptr %t42
  br i1 %t36, label %L630, label %L631
L630:
  %t43 = call i32 @memcmp (ptr %a.data, ptr %a.data.38, i64 %t24)
  %t44 = icmp eq i32 %t43, 0
  store i1 %t44, ptr %t42
  br label %L631
L631:
  %t45 = load i1, ptr %t42
  %t46 = or i1 %t41, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L632, label %L633  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L632:
  ; [note_routes.adb:228:10]
  ; RETURN from List
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L633:
  br label %L629
  ; -- END IF
L629:
  ; [note_routes.adb:230:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.51 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.51, ptr %ss.mark.50
  ; [note_routes.adb:231:10]
  ; CONST Db : ptr
  ; apply Database (function)
  %t53 = call ptr @note_routes__database_s2452536810(ptr %request_s15460)
  store ptr %t53, ptr %db_s15463
  ; [note_routes.adb:232:10]
  ; VAR Result : ptr
  %t54 = getelementptr i8, ptr %result_s15464, i64 0
  call void @llvm.memset.p0.i64(ptr %t54, i8 0, i64 27, i1 false)  ; cleared
  %t55 = getelementptr i8, ptr %result_s15464, i64 0
  %t57 = getelementptr i8, ptr %t55, i64 0  ; Succeeded default
  store i8 0, ptr %t57
  %t61 = sext i32 1 to i64
  %t62 = sext i32 5 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t69 = sext i32 1 to i64
  %t70 = sext i32 5 to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = sext i32 1 to i64
  %t76 = sext i32 5 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = sext i32 1 to i64
  %t82 = sext i32 5 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = icmp ne i64 %t80, 0
  %t88 = icmp ne i64 %t66, 0
  %t89 = or i1 %t87, %t88
  %t90 = icmp ne i64 %t74, %t86
  %t91 = and i1 %t90, %t89
  br i1 %t91, label %L634, label %L635, !prof !0
L634:
  br label %L636
L636:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t92)  ; length check failed
  unreachable
L635:
  %t95 = icmp ne i32 1, 1
  br i1 %t95, label %L637, label %L638, !prof !0
L637:
  br label %L636  ; record component array default does not slide
L638:
  %t96 = getelementptr i8, ptr %t55, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t96, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t97 = add i32 0, 1
  %t100 = icmp sge i32 %t97, 1
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L640, label %L639, !prof !1
L639:
  br label %L636  ; bound check
L640:
  %t103 = getelementptr i8, ptr %t55, i64 6  ; First_Field default
  store i32 %t97, ptr %t103
  %t104 = add i32 0, 0
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L642, label %L641, !prof !1
L641:
  br label %L636  ; bound check
L642:
  %t110 = getelementptr i8, ptr %t55, i64 10  ; Row_Count default
  store i32 %t104, ptr %t110
  %t111 = add i32 0, 0
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L644, label %L643, !prof !1
L643:
  br label %L636  ; bound check
L644:
  %t117 = getelementptr i8, ptr %t55, i64 14  ; Column_Count default
  store i32 %t111, ptr %t117
  %t118 = add i32 0, 0
  %t121 = icmp sge i32 %t118, 0
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L646, label %L645, !prof !1
L645:
  br label %L636  ; bound check
L646:
  %t124 = getelementptr i8, ptr %t55, i64 18  ; Affected_Rows default
  store i32 %t118, ptr %t124
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L648, label %L647, !prof !1
L647:
  br label %L636  ; bound check
L648:
  %t131 = getelementptr i8, ptr %t55, i64 22  ; First_Name default
  store i32 %t125, ptr %t131
  %t133 = getelementptr i8, ptr %t55, i64 26  ; As_Text default
  store i8 0, ptr %t133
  ; [note_routes.adb:233:10]
  ; VAR Json : ptr
  %t138 = getelementptr i8, ptr %response_s15461, i64 23  ; field
  %t136 = getelementptr i8, ptr %t138, i64 0  ; 'Access
  %t139 = ptrtoint ptr %t136 to i64
  store i64 %t139, ptr @__rt_cbnd_3
  store i64 %t139, ptr %t140
  %t142 = getelementptr i8, ptr %json_s15465, i64 0
  call void @llvm.memset.p0.i64(ptr %t142, i8 0, i64 203, i1 false)  ; cleared
  %t143 = getelementptr i8, ptr %json_s15465, i64 0
  %t144 = load i64, ptr %t140
  %t145 = inttoptr i64 %t144 to ptr
  %t146 = icmp eq ptr %t145, null
  br i1 %t146, label %L649, label %L650, !prof !0
L649:
  br label %L636  ; access check (null exclusion)
L650:
  %t147 = getelementptr i8, ptr %t143, i64 0  ; field
  store ptr %t145, ptr %t147  ; .Into
  %t148 = getelementptr i8, ptr %t143, i64 0  ; field
  %t149 = load ptr, ptr %t148  ; .Into
  store ptr %t149, ptr %t150
  %t151 = getelementptr i8, ptr %t143, i64 0  ; Into disc bind
  %t152 = getelementptr i8, ptr %t143, i64 8  ; State
  %t153 = add i32 0, 0
  %t156 = icmp sge i32 %t153, 0
  %t157 = icmp sle i32 %t153, 64
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L652, label %L651, !prof !1
L651:
  br label %L636  ; bound check
L652:
  %t159 = getelementptr i8, ptr %t152, i64 192  ; Current default
  %t160 = trunc i32 %t153 to i8
  store i8 %t160, ptr %t159
  %t162 = getelementptr i8, ptr %t152, i64 193  ; Done default
  store i8 0, ptr %t162
  %t164 = getelementptr i8, ptr %t152, i64 194  ; Sound default
  store i8 1, ptr %t164
  %t167 = getelementptr i8, ptr %t152, i64 0  ; Levels
  %t171 = icmp uge i64 0, 64
  br i1 %t171, label %L656, label %L653, !prof !5  ; -> loop.exit / loop.init
L653:
  store i64 0, ptr %t169
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L654
L654:
  %t173 = load i64, ptr %t169
  %t174 = mul i64 %t173, 3
  %t175 = getelementptr i8, ptr %t167, i64 %t174
  %t177 = getelementptr i8, ptr %t175, i64 0  ; In_Object default
  store i8 0, ptr %t177
  %t179 = getelementptr i8, ptr %t175, i64 1  ; Has_Items default
  store i8 0, ptr %t179
  %t181 = getelementptr i8, ptr %t175, i64 2  ; After_Key default
  store i8 0, ptr %t181
  br label %L655
L655:
  %t182 = add nuw i64 %t173, 1
  store i64 %t182, ptr %t169
  %t183 = icmp ult i64 %t182, 64
  br i1 %t183, label %L654, label %L656
L656:
  store i32 0, ptr %t184
  %t185 = call ptr @__ada_master_current()
  store ptr %t185, ptr %t186
  br label %L657
L659:
  %t187 = load ptr, ptr %t186
  call void @__ada_master_unwind(ptr %t187)
  br label %L658
L657:
  ; [note_routes.adb:235:10]
  ; CALL Query
  ; apply Query (procedure)
  %t188 = load ptr, ptr %db_s15463
  %t189 = icmp eq ptr %t188, null
  br i1 %t189, label %L661, label %L662, !prof !0
L661:
  %t190 = ptrtoint ptr @__exc.constraint_error to i64
  %t191 = inttoptr i64 %t190 to ptr
  store ptr %t191, ptr @__current_exception  ; access check (null dereference)
  %t192 = load ptr, ptr @__pending_detail
  store ptr %t192, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L659
L662:
  %t193 = load ptr, ptr @note_routes__list_notes  ; storage of a record sized by its discriminants
  ; apply Str_UTF8 (type conversion)
  %t195 = load {ptr, ptr}, ptr %user_s15462
  %a.bounds.196 = extractvalue {ptr, ptr} %t195, 1
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.196, i32 0
  %a1.first.198 = load i32, ptr %a1.first.addr.197
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.196, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  %t203 = icmp sle i32 %a1.first.198, %a1.last.200
  %t204 = icmp slt i32 %a1.first.198, 1
  %t205 = icmp sgt i32 %a1.first.198, 2147483647
  %t206 = or i1 %t204, %t205  ; low bound outside index subtype
  %t207 = icmp slt i32 %a1.last.200, 1
  %t208 = icmp sgt i32 %a1.last.200, 2147483647
  %t209 = or i1 %t207, %t208  ; high bound outside index subtype
  %t210 = or i1 %t206, %t209
  %t211 = and i1 %t203, %t210  ; non-null dim bound outside index subtype
  br i1 %t211, label %L663, label %L664, !prof !0
L663:
  %t212 = ptrtoint ptr @__exc.constraint_error to i64
  %t213 = inttoptr i64 %t212 to ptr
  store ptr %t213, ptr @__current_exception  ; array bound outside target index subtype
  %t214 = load ptr, ptr @__pending_detail
  store ptr %t214, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L659
L664:
  %t215 = invoke ptr @sparrow__postgres__queries___2b_s3969984844({ptr, ptr} %t195)
          to label %L665 unwind label %L660
L665:
  store ptr %t215, ptr %t216
  store i32 1, ptr %t184
  %t217 = getelementptr i8, ptr %t194, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t217, ptr %t215, i64 42, i1 false)
  store ptr null, ptr %t216
  store i32 0, ptr %t184
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.221
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.222
  %fat.data.223 = insertvalue {ptr, ptr} undef, ptr %t194, 0
  %fat.224 = insertvalue {ptr, ptr} %fat.data.223, ptr %a.bounds.slot, 1
  %a.bounds.225 = extractvalue {ptr, ptr} %fat.224, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.225, i32 1
  %a1.last.229 = load i32, ptr %a1.last.addr.228
  %t230 = sext i32 %a1.first.227 to i64
  %t231 = sext i32 %a1.last.229 to i64
  %t232 = sub i64 %t231, %t230
  %t233 = add i64 %t232, 1
  %t234 = icmp sgt i64 %t230, %t231
  %t235 = select i1 %t234, i64 0, i64 %t233
  store ptr %t194, ptr %t236
  store i64 %t235, ptr %t237
  store i32 1, ptr %t184
  invoke void @sparrow__postgres__queries__query_s4166428619(ptr %t188, ptr %t193, {ptr, ptr} %fat.224, ptr %result_s15464)
          to label %L666 unwind label %L660
L666:
  br label %L667
L660:
  %t239 = landingpad { ptr, i32 }
          cleanup
  br label %L659
L658:
  %t240 = call i64 @__ada_current_exception()
  %t241 = load ptr, ptr @__reported_detail
  %t242 = call ptr @__ada_master_current()
  store ptr %t242, ptr %t243
  br label %L668
L670:
  %t244 = load ptr, ptr %t243
  call void @__ada_master_unwind(ptr %t244)
  br label %L669
L668:
  br label %L672
L672:
  %t245 = load i32, ptr %t184
  switch i32 %t245, label %L673 [ i32 1, label %L674 ]
L674:
  store i32 0, ptr %t184
  %t246 = load ptr, ptr %t236
  %t247 = icmp ne ptr %t246, null
  br i1 %t247, label %L675, label %L672
L675:
  store ptr null, ptr %t236
  %t248 = load i64, ptr %t237
  %t252 = sub i64 %t248, 1
  %t253 = icmp eq i64 %t248, 0
  br i1 %t253, label %L679, label %L676, !prof !5  ; -> loop.exit / loop.init
L676:
  store i64 %t252, ptr %t251
  %iteration.mark.254 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L677
L677:
  %t255 = load i64, ptr %t251
  %t256 = mul i64 %t255, 42
  %t257 = getelementptr i8, ptr %t246, i64 %t256
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t257)
          to label %L680 unwind label %L671
L680:
  br label %L678
L678:
  %t258 = icmp eq i64 %t255, 0
  br i1 %t258, label %L679, label %L681  ; -> loop.exit / loop.inc
L681:
  %t259 = sub nuw i64 %t255, 1
  store i64 %t259, ptr %t251
  br label %L677
L679:
  br label %L672
L671:
  %t260 = landingpad { ptr, i32 }
          cleanup
  br label %L670
L669:
  store i8 1, ptr @__finalize_failed
  br label %L672
L673:
  %t261 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t262 = icmp ne i8 %t261, 0
  br i1 %t262, label %L682, label %L683, !prof !0
L682:
  br label %L684
L684:
  %t263 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t263)  ; a Finalize propagated an exception
  unreachable
L683:
  store ptr %t241, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t240)  ; propagates after finalization
  unreachable
L667:
  %t264 = call ptr @__ada_master_current()
  store ptr %t264, ptr %t265
  br label %L685
L687:
  %t266 = load ptr, ptr %t265
  call void @__ada_master_unwind(ptr %t266)
  br label %L686
L685:
  br label %L689
L689:
  %t267 = load i32, ptr %t184
  switch i32 %t267, label %L690 [ i32 1, label %L691 ]
L691:
  store i32 0, ptr %t184
  %t268 = load ptr, ptr %t236
  %t269 = icmp ne ptr %t268, null
  br i1 %t269, label %L692, label %L689
L692:
  store ptr null, ptr %t236
  %t270 = load i64, ptr %t237
  %t274 = sub i64 %t270, 1
  %t275 = icmp eq i64 %t270, 0
  br i1 %t275, label %L696, label %L693, !prof !5  ; -> loop.exit / loop.init
L693:
  store i64 %t274, ptr %t273
  %iteration.mark.276 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L694
L694:
  %t277 = load i64, ptr %t273
  %t278 = mul i64 %t277, 42
  %t279 = getelementptr i8, ptr %t268, i64 %t278
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t279)
          to label %L697 unwind label %L688
L697:
  br label %L695
L695:
  %t280 = icmp eq i64 %t277, 0
  br i1 %t280, label %L696, label %L698  ; -> loop.exit / loop.inc
L698:
  %t281 = sub nuw i64 %t277, 1
  store i64 %t281, ptr %t273
  br label %L694
L696:
  br label %L689
L688:
  %t282 = landingpad { ptr, i32 }
          cleanup
  br label %L687
L686:
  store i8 1, ptr @__finalize_failed
  br label %L689
L690:
  %t283 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t284 = icmp ne i8 %t283, 0
  br i1 %t284, label %L699, label %L700, !prof !0
L699:
  br label %L684  ; a Finalize propagated an exception
L700:
  ; [note_routes.adb:236:10]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t287 = load {ptr, ptr}, ptr @sparrow__http__application_json
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s15461, i16 200, {ptr, ptr} %t287)
  ; [note_routes.adb:237:10]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t289 = add i32 2, 0  ; static level of the master in hand
  %t290 = add i32 %t289, 1  ; the callee's activation level
  %t291 = add i32 2, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s15465, i32 %t290, i32 %t291)
  ; [note_routes.adb:238:10]
  ; FOR Row IN  ... LOOP
  ; -- where the loop parameter Row is
  ; -- the domain, evaluated once
  ; apply Rows (function)
  %t292 = load ptr, ptr %db_s15463
  %t294 = icmp eq ptr %t292, null
  br i1 %t294, label %L701, label %L702, !prof !0
L701:
  br label %L636  ; access check (null dereference)
L702:
  %t296 = call i312 @sparrow__postgres__queries__rows_s2600542902(ptr %t292, ptr %result_s15464)
  store i312 %t296, ptr %t297, align 8
  ; -- the first cursor
  %t299 = call i312 @sparrow__postgres__queries__first_s2790885211(ptr %t297)
  store i312 %t299, ptr %t300, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t298, ptr %t300, i64 39, i1 false)  ; the cursor
  %iteration.mark.301 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L703
  ; -- loop header (L703): has the cursor an element?
L703:
  %t302 = call i8 @sparrow__postgres__queries__has_element_s3657078450(ptr %t298)
  %t303 = icmp ne i8 %t302, 0
  br i1 %t303, label %L704, label %L706  ; Has_Element -> body/exit
L704:
  ; -- what the loop parameter denotes in this iteration
  store ptr %t298, ptr %row__denoted_s15466  ; what the loop parameter denotes
  ; [note_routes.adb:239:13]
  ; CALL Write_Note
  ; apply Write_Note (procedure)
  %t305 = load ptr, ptr %row__denoted_s15466  ; renamed address
  %t306 = add i32 2, 0  ; static level of the master in hand
  %t307 = add i32 %t306, 1  ; the callee's activation level
  %t308 = add i32 2, 0  ; static level
  call void @note_routes__write_note_s2447189433(ptr %json_s15465, ptr %t305, i32 %t307, i32 %t308)
  br label %L705
L705:
  ; -- the next cursor
  %t309 = call i312 @sparrow__postgres__queries__next_s2283590239(ptr %t297, ptr %t298)
  store i312 %t309, ptr %t310, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t298, ptr %t310, i64 39, i1 false)  ; the cursor
  ; -- back to loop header
  br label %L703
  ; -- END LOOP (L706)
L706:
  ; [note_routes.adb:241:10]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t312 = add i32 2, 0  ; static level of the master in hand
  %t313 = add i32 %t312, 1  ; the callee's activation level
  %t314 = add i32 2, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s15465, i32 %t313, i32 %t314)
  %ss.mark.held.315 = load { ptr, i64, i64 }, ptr %ss.mark.50
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.315)  ; secondary stack master left
  %ss.mark.held.316 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.316)  ; secondary stack master left
  ret void
}

  ; [note_routes.adb:245:4]
  ; CONST Note_Rules : {ptr, ptr}
@note_routes__note_rules.data = linkonce_odr global [1 x [94 x i8]] zeroinitializer
@note_routes__note_rules.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 1 }
@note_routes__note_rules = linkonce_odr constant {ptr, ptr} { ptr @note_routes__note_rules.data, ptr @note_routes__note_rules.bounds }

; ============================================================
; PROCEDURE Create
  ; [note_routes.adb:247:4]
; ============================================================
define void @note_routes__create_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [80 x i8], align 16  ; the state of the types this activation elaborates
  %ss.mark = alloca { ptr, i64, i64 }
  %user_s15471 = alloca {ptr, ptr}
  %t42 = alloca i1  ; whether the elements agree
  %ss.mark.50 = alloca { ptr, i64, i64 }
  %t52 = alloca i32  ; finalization cursor
  %t54 = alloca ptr
  %t59 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_4
  %t60 = load i64, ptr @__rt_cbnd_4
  store i64 %t60, ptr %t59
  %t64 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_5
  %t65 = load i64, ptr @__rt_cbnd_5
  store i64 %t65, ptr %t64
  %t69 = getelementptr i8, ptr %__type_state, i64 16  ; this activation's __rt_rec_6_off0
  %t70 = load i64, ptr @__rt_rec_6_off0
  store i64 %t70, ptr %t69
  %t73 = getelementptr i8, ptr %__type_state, i64 24  ; this activation's __rt_rec_6_off1
  %t74 = load i64, ptr @__rt_rec_6_off1
  store i64 %t74, ptr %t73
  %t77 = getelementptr i8, ptr %__type_state, i64 32  ; this activation's __rt_rec_6_off2
  %t78 = load i64, ptr @__rt_rec_6_off2
  store i64 %t78, ptr %t77
  %t81 = getelementptr i8, ptr %__type_state, i64 40  ; this activation's __rt_rec_6_off3
  %t82 = load i64, ptr @__rt_rec_6_off3
  store i64 %t82, ptr %t81
  %t85 = getelementptr i8, ptr %__type_state, i64 48  ; this activation's __rt_rec_6_off4
  %t86 = load i64, ptr @__rt_rec_6_off4
  store i64 %t86, ptr %t85
  %t98 = getelementptr i8, ptr %__type_state, i64 56  ; this activation's __rt_rec_6_off5
  %t99 = load i64, ptr @__rt_rec_6_off5
  store i64 %t99, ptr %t98
  %t102 = getelementptr i8, ptr %__type_state, i64 64  ; this activation's __rt_rec_6_off6
  %t103 = load i64, ptr @__rt_rec_6_off6
  store i64 %t103, ptr %t102
  %t106 = getelementptr i8, ptr %__type_state, i64 72  ; this activation's __rt_rec_6_size
  %t107 = load i64, ptr @__rt_rec_6_size
  store i64 %t107, ptr %t106
  %t165 = alloca i32
  %t169 = alloca i32
  %t206 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t288 = alloca ptr  ; finalizable object
  store ptr null, ptr %t288
  %db_s15473 = alloca ptr, align 8
  %result_s15474 = alloca [27 x i8], align 8  ; record type
  %t453 = alloca i1  ; whether the elements agree
  %t478 = alloca ptr
  %t493 = alloca i32  ; finalization cursor
  %t495 = alloca ptr
  %t503 = alloca [84 x i8]  ; array aggregate (composite elems)
  %t525 = alloca ptr  ; anonymous object
  store ptr null, ptr %t525
  %t537 = alloca ptr  ; anonymous object
  store ptr null, ptr %t537
  %a.bounds.slot.541 = alloca [2 x i32]  ; bounds for 1 dims
  %t557 = alloca ptr  ; anonymous object
  store ptr null, ptr %t557
  %t558 = alloca i64  ; anonymous element count
  %t564 = alloca ptr
  %t572 = alloca i64  ; element index
  %t590 = alloca ptr
  %t598 = alloca i64  ; element index
  %t621 = alloca ptr
  %t631 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L708, label %L707, !prof !1  ; stack extent probe
L707:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L708
L708:
  %request_s15469 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15470 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [note_routes.adb:248:7]
  ; CONST User : {ptr, ptr}
  ; apply Caller (function)
  %t9 = call {ptr, ptr} @note_routes__caller_s4143826191(ptr %request_s15469, ptr %response_s15470)
  store {ptr, ptr} %t9, ptr %user_s15471  ; the object IS the result
  ; [note_routes.adb:250:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %user_s15471
  %t11 = getelementptr [0 x i8], ptr @.str37, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd38, 1
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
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
  %a.bounds.25 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = icmp eq i64 %t24, %t35
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.data.38 = extractvalue {ptr, ptr} %fat, 0
  %t39 = icmp eq i64 %t24, 0
  %t40 = icmp eq i64 %t35, 0
  %t41 = and i1 %t39, %t40
  store i1 %t36, ptr %t42
  br i1 %t36, label %L710, label %L711
L710:
  %t43 = call i32 @memcmp (ptr %a.data, ptr %a.data.38, i64 %t24)
  %t44 = icmp eq i32 %t43, 0
  store i1 %t44, ptr %t42
  br label %L711
L711:
  %t45 = load i1, ptr %t42
  %t46 = or i1 %t41, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L712, label %L713  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L712:
  ; [note_routes.adb:251:10]
  ; RETURN from Create
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L713:
  br label %L709
  ; -- END IF
L709:
  ; [note_routes.adb:253:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.51 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.51, ptr %ss.mark.50
  store i32 0, ptr %t52
  %t53 = call ptr @__ada_master_current()
  store ptr %t53, ptr %t54
  br label %L714
L716:
  %t55 = load ptr, ptr %t54
  call void @__ada_master_unwind(ptr %t55)
  br label %L715
L714:
  ; [note_routes.adb:254:10]
  ; VAR Fields : ptr
  ; apply Json_Nodes (function)
  %t57 = invoke i32 @sparrow__http__requests__json_nodes_s2351373030(ptr %request_s15469)
          to label %L718 unwind label %L717
L718:
  %t58 = sext i32 %t57 to i64
  store i64 %t58, ptr @__rt_cbnd_4
  store i64 %t58, ptr %t59
  ; apply Json_Text (function)
  %t62 = invoke i32 @sparrow__http__requests__json_text_s4013837098(ptr %request_s15469)
          to label %L719 unwind label %L717
L719:
  %t63 = sext i32 %t62 to i64
  store i64 %t63, ptr @__rt_cbnd_5
  store i64 %t63, ptr %t64
  %t66 = load i64, ptr %t59
  %t67 = load i64, ptr %t64
  store i64 0, ptr @__rt_rec_6_off0
  store i64 0, ptr %t69
  %t72 = add i64 0, 4
  store i64 %t72, ptr @__rt_rec_6_off1
  store i64 %t72, ptr %t73
  %t76 = add i64 %t72, 4
  store i64 %t76, ptr @__rt_rec_6_off2
  store i64 %t76, ptr %t77
  %t80 = add i64 %t76, 16
  store i64 %t80, ptr @__rt_rec_6_off3
  store i64 %t80, ptr %t81
  %t84 = add i64 %t80, 4
  store i64 %t84, ptr @__rt_rec_6_off4
  store i64 %t84, ptr %t85
  %t89 = sext i64 1 to i128
  %t90 = sext i64 %t67 to i128
  %t91 = sub i128 %t90, %t89
  %t92 = add i128 %t91, 1
  %t93 = icmp sgt i128 %t89, %t90
  %t94 = select i1 %t93, i128 0, i128 %t92
  %t95 = trunc i128 %t94 to i64
  %t96 = mul i64 1, %t95
  %t97 = add i64 %t84, %t96
  store i64 %t97, ptr @__rt_rec_6_off5
  store i64 %t97, ptr %t98
  %t101 = add i64 %t97, 4
  store i64 %t101, ptr @__rt_rec_6_off6
  store i64 %t101, ptr %t102
  %t105 = add i64 %t101, 1
  store i64 %t105, ptr @__rt_rec_6_size
  store i64 %t105, ptr %t106
  %t109 = load i64, ptr %t106
  %t108 = add i64 %t109, 0  ; rt record size
  %stack.now.110 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.111 = ptrtoint ptr %stack.now.110 to i64
  %frame.reaches = sub i64 %stack.now.addr.111, %t108  ; where this frame reaches
  %stack.floor.113 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.114 = icmp ugt i64 %frame.reaches, %stack.floor.113
  br i1 %stack.fits.114, label %L721, label %L720, !prof !1  ; stack extent probe
L720:
  invoke void @__ada_stack_check(i64 %t108)  ; storage exhaustion check
          to label %L722 unwind label %L717
L722:
  br label %L721
L721:
  %t115 = alloca i8, i64 %t108, align 16  ; record sized by its discriminants
  call void asm sideeffect "", "r"(ptr %t115)
  %fields_s15472 = getelementptr i8, ptr %t115, i64 0  ; record sized by its discriminants
  %t116 = getelementptr i8, ptr %fields_s15472, i64 0
  call void @llvm.memset.p0.i64(ptr %t116, i8 0, i64 %t108, i1 false)  ; cleared before initialisation
  %t117 = getelementptr i8, ptr %fields_s15472, i64 0
  %t118 = load i64, ptr %t59
  %t119 = trunc i64 %t118 to i32
  %t122 = icmp sge i32 %t119, 1
  %t123 = icmp sle i32 %t119, 1048576
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L724, label %L723, !prof !1
L723:
  %t125 = ptrtoint ptr @__exc.constraint_error to i64
  %t126 = inttoptr i64 %t125 to ptr
  store ptr %t126, ptr @__current_exception  ; bound check
  %t127 = load ptr, ptr @__pending_detail
  store ptr %t127, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L724:
  %t128 = load i64, ptr %t69
  %t129 = getelementptr i8, ptr %t117, i64 %t128  ; placed field
  store i32 %t119, ptr %t129  ; .Node_Capacity
  %t130 = load i64, ptr %t64
  %t131 = trunc i64 %t130 to i32
  %t134 = icmp sge i32 %t131, 1
  %t135 = icmp sle i32 %t131, 2147483647
  %t136 = and i1 %t134, %t135
  br i1 %t136, label %L726, label %L725, !prof !1
L725:
  %t137 = ptrtoint ptr @__exc.constraint_error to i64
  %t138 = inttoptr i64 %t137 to ptr
  store ptr %t138, ptr @__current_exception  ; bound check
  %t139 = load ptr, ptr @__pending_detail
  store ptr %t139, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L726:
  %t140 = load i64, ptr %t73
  %t141 = getelementptr i8, ptr %t117, i64 %t140  ; placed field
  store i32 %t131, ptr %t141  ; .Text_Capacity
  %t143 = load i64, ptr %t64
  %t144 = trunc i64 %t143 to i32
  %t145 = icmp sgt i32 1, %t144
  br i1 %t145, label %L727, label %L728
L728:
  %t148 = icmp sge i32 1, 1
  %t149 = icmp sle i32 1, 2147483647
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L730, label %L729, !prof !1
L729:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; bound check
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L730:
  %t156 = icmp sge i32 %t144, 1
  %t157 = icmp sle i32 %t144, 2147483647
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L732, label %L731, !prof !1
L731:
  %t159 = ptrtoint ptr @__exc.constraint_error to i64
  %t160 = inttoptr i64 %t159 to ptr
  store ptr %t160, ptr @__current_exception  ; bound check
  %t161 = load ptr, ptr @__pending_detail
  store ptr %t161, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L732:
  br label %L727
L727:
  %t162 = load i64, ptr %t69
  %t163 = getelementptr i8, ptr %t117, i64 %t162  ; placed field
  %t164 = load i32, ptr %t163  ; .Node_Capacity
  store i32 %t164, ptr %t165
  %t166 = load i64, ptr %t73
  %t167 = getelementptr i8, ptr %t117, i64 %t166  ; placed field
  %t168 = load i32, ptr %t167  ; .Text_Capacity
  store i32 %t168, ptr %t169
  %t170 = load i64, ptr %t69
  %t171 = getelementptr i8, ptr %t117, i64 %t170  ; Node_Capacity disc bind
  %t172 = load i64, ptr %t73
  %t173 = getelementptr i8, ptr %t117, i64 %t172  ; Text_Capacity disc bind
  %t174 = add i32 0, 0
  %t177 = icmp sge i32 %t174, 0
  %t178 = icmp sle i32 %t174, 1048576
  %t179 = and i1 %t177, %t178
  br i1 %t179, label %L734, label %L733, !prof !1
L733:
  %t180 = ptrtoint ptr @__exc.constraint_error to i64
  %t181 = inttoptr i64 %t180 to ptr
  store ptr %t181, ptr @__current_exception  ; bound check
  %t182 = load ptr, ptr @__pending_detail
  store ptr %t182, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L734:
  %t183 = load i64, ptr %t81
  %t184 = getelementptr i8, ptr %t117, i64 %t183  ; Node_Total rt default
  store i32 %t174, ptr %t184
  %t186 = load i32, ptr %t169
  %t187 = sext i32 1 to i64
  %t188 = sext i32 %t186 to i64
  %t189 = sub i64 %t188, %t187
  %t190 = add i64 %t189, 1
  %t191 = icmp sgt i64 %t187, %t188
  %t192 = select i1 %t191, i64 0, i64 %t190
  %t193 = mul i64 %t192, 1
  %t194 = icmp slt i64 %t193, 0
  %t195 = select i1 %t194, i64 0, i64 %t193
  %t196 = icmp ugt i64 %t195, 2147483647
  br i1 %t196, label %L735, label %L736, !prof !0
L735:
  %t197 = ptrtoint ptr @__exc.storage_error to i64
  %t198 = inttoptr i64 %t197 to ptr
  store ptr %t198, ptr @__current_exception  ; aggregate size exceeds INTEGER range
  %t199 = load ptr, ptr @__pending_detail
  store ptr %t199, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L736:
  %stack.now.200 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.201 = ptrtoint ptr %stack.now.200 to i64
  %frame.reaches.202 = sub i64 %stack.now.addr.201, %t195  ; where this frame reaches
  %stack.floor.203 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.204 = icmp ugt i64 %frame.reaches.202, %stack.floor.203
  br i1 %stack.fits.204, label %L738, label %L737, !prof !1  ; stack extent probe
L737:
  invoke void @__ada_stack_check(i64 %t195)  ; storage exhaustion check
          to label %L739 unwind label %L717
L739:
  br label %L738
L738:
  %t205 = alloca i8, i64 %t195, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t205)
  %t207 = icmp sgt i32 1, %t186
  br i1 %t207, label %L743, label %L740, !prof !5  ; -> loop.exit / loop.init
L740:
  store i32 1, ptr %t206
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L741
L741:
  %t209 = load i32, ptr %t206
  %t210 = sub i32 %t209, 1
  %t211 = add i8 0, 32
  %t214 = zext i8 %t211 to i32
  %t215 = icmp sge i32 %t214, 0
  %t216 = icmp sle i32 %t214, 255
  %t217 = and i1 %t215, %t216
  br i1 %t217, label %L745, label %L744, !prof !1
L744:
  %t218 = ptrtoint ptr @__exc.constraint_error to i64
  %t219 = inttoptr i64 %t218 to ptr
  store ptr %t219, ptr @__current_exception  ; bound check
  %t220 = load ptr, ptr @__pending_detail
  store ptr %t220, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L745:
  %t221 = getelementptr i8, ptr %t205, i32 %t210
  store i8 %t211, ptr %t221
  br label %L742
L742:
  %t222 = icmp eq i32 %t209, %t186
  br i1 %t222, label %L743, label %L746  ; -> loop.exit / loop.inc
L746:
  %t223 = add nsw i32 %t209, 1
  store i32 %t223, ptr %t206
  br label %L741
L743:
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.225
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t186, ptr %a1.last.addr.226
  %fat.data.227 = insertvalue {ptr, ptr} undef, ptr %t205, 0
  %fat.228 = insertvalue {ptr, ptr} %fat.data.227, ptr %a.bounds.slot, 1
  %t231 = icmp ne i32 1, 1
  br i1 %t231, label %L747, label %L748, !prof !0
L747:
  %t232 = ptrtoint ptr @__exc.constraint_error to i64
  %t233 = inttoptr i64 %t232 to ptr
  store ptr %t233, ptr @__current_exception  ; record component array default does not slide
  %t234 = load ptr, ptr @__pending_detail
  store ptr %t234, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L748:
  %t235 = load i64, ptr %t85
  %t236 = getelementptr i8, ptr %t117, i64 %t235  ; Text rt default
  %a.data.237 = extractvalue {ptr, ptr} %fat.228, 0
  %a.bounds.238 = extractvalue {ptr, ptr} %fat.228, 1
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %a.bounds.238, i32 0
  %a1.first.240 = load i32, ptr %a1.first.addr.239
  %a1.last.addr.241 = getelementptr inbounds i32, ptr %a.bounds.238, i32 1
  %a1.last.242 = load i32, ptr %a1.last.addr.241
  %t243 = sext i32 %a1.first.240 to i64
  %t244 = sext i32 %a1.last.242 to i64
  %t245 = sub i64 %t244, %t243
  %t246 = add i64 %t245, 1
  %t247 = icmp sgt i64 %t243, %t244
  %t248 = select i1 %t247, i64 0, i64 %t246
  call void @llvm.memcpy.p0.p0.i64(ptr %t236, ptr %a.data.237, i64 %t248, i1 false)
  %t249 = add i32 0, 0
  %t252 = icmp sge i32 %t249, 0
  %t253 = icmp sle i32 %t249, 2147483647
  %t254 = and i1 %t252, %t253
  br i1 %t254, label %L750, label %L749, !prof !1
L749:
  %t255 = ptrtoint ptr @__exc.constraint_error to i64
  %t256 = inttoptr i64 %t255 to ptr
  store ptr %t256, ptr @__current_exception  ; bound check
  %t257 = load ptr, ptr @__pending_detail
  store ptr %t257, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L750:
  %t258 = load i64, ptr %t98
  %t259 = getelementptr i8, ptr %t117, i64 %t258  ; Text_Length rt default
  store i32 %t249, ptr %t259
  %t261 = load i64, ptr %t102
  %t262 = getelementptr i8, ptr %t117, i64 %t261  ; Parsed rt default
  store i8 0, ptr %t262
  %t263 = load i64, ptr %t77
  %t264 = getelementptr i8, ptr %t117, i64 %t263  ; Nodes
  store {ptr, ptr} zeroinitializer, ptr %t264  ; access default = null
  %t266 = load i64, ptr %t73
  %t267 = getelementptr i8, ptr %t117, i64 %t266  ; placed field
  %t268 = load i32, ptr %t267  ; .Text_Capacity
  %t269 = icmp sgt i32 1, %t268
  br i1 %t269, label %L751, label %L752
L752:
  %t272 = icmp sge i32 1, 1
  %t273 = icmp sle i32 1, 2147483647
  %t274 = and i1 %t272, %t273
  br i1 %t274, label %L754, label %L753, !prof !1
L753:
  %t275 = ptrtoint ptr @__exc.constraint_error to i64
  %t276 = inttoptr i64 %t275 to ptr
  store ptr %t276, ptr @__current_exception  ; bound check
  %t277 = load ptr, ptr @__pending_detail
  store ptr %t277, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L754:
  %t280 = icmp sge i32 %t268, 1
  %t281 = icmp sle i32 %t268, 2147483647
  %t282 = and i1 %t280, %t281
  br i1 %t282, label %L756, label %L755, !prof !1
L755:
  %t283 = ptrtoint ptr @__exc.constraint_error to i64
  %t284 = inttoptr i64 %t283 to ptr
  store ptr %t284, ptr @__current_exception  ; bound check
  %t285 = load ptr, ptr @__pending_detail
  store ptr %t285, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L756:
  br label %L751
L751:
  invoke void @sparrow__json__document.initialize(ptr %fields_s15472)
          to label %L757 unwind label %L717
L757:
  store ptr %fields_s15472, ptr %t288
  store i32 1, ptr %t52
  ; [note_routes.adb:255:10]
  ; VAR Db : ptr
  store ptr null, ptr %db_s15473  ; default null
  ; [note_routes.adb:256:10]
  ; VAR Result : ptr
  %t289 = getelementptr i8, ptr %result_s15474, i64 0
  call void @llvm.memset.p0.i64(ptr %t289, i8 0, i64 27, i1 false)  ; cleared
  %t290 = getelementptr i8, ptr %result_s15474, i64 0
  %t292 = getelementptr i8, ptr %t290, i64 0  ; Succeeded default
  store i8 0, ptr %t292
  %t296 = sext i32 1 to i64
  %t297 = sext i32 5 to i64
  %t298 = sub i64 %t297, %t296
  %t299 = add i64 %t298, 1
  %t300 = icmp sgt i64 %t296, %t297
  %t301 = select i1 %t300, i64 0, i64 %t299
  %t304 = sext i32 1 to i64
  %t305 = sext i32 5 to i64
  %t306 = sub i64 %t305, %t304
  %t307 = add i64 %t306, 1
  %t308 = icmp sgt i64 %t304, %t305
  %t309 = select i1 %t308, i64 0, i64 %t307
  %t310 = sext i32 1 to i64
  %t311 = sext i32 5 to i64
  %t312 = sub i64 %t311, %t310
  %t313 = add i64 %t312, 1
  %t314 = icmp sgt i64 %t310, %t311
  %t315 = select i1 %t314, i64 0, i64 %t313
  %t316 = sext i32 1 to i64
  %t317 = sext i32 5 to i64
  %t318 = sub i64 %t317, %t316
  %t319 = add i64 %t318, 1
  %t320 = icmp sgt i64 %t316, %t317
  %t321 = select i1 %t320, i64 0, i64 %t319
  %t322 = icmp ne i64 %t315, 0
  %t323 = icmp ne i64 %t301, 0
  %t324 = or i1 %t322, %t323
  %t325 = icmp ne i64 %t309, %t321
  %t326 = and i1 %t325, %t324
  br i1 %t326, label %L758, label %L759, !prof !0
L758:
  %t327 = ptrtoint ptr @__exc.constraint_error to i64
  %t328 = inttoptr i64 %t327 to ptr
  store ptr %t328, ptr @__current_exception  ; length check failed
  %t329 = load ptr, ptr @__pending_detail
  store ptr %t329, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L759:
  %t332 = icmp ne i32 1, 1
  br i1 %t332, label %L760, label %L761, !prof !0
L760:
  %t333 = ptrtoint ptr @__exc.constraint_error to i64
  %t334 = inttoptr i64 %t333 to ptr
  store ptr %t334, ptr @__current_exception  ; record component array default does not slide
  %t335 = load ptr, ptr @__pending_detail
  store ptr %t335, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L761:
  %t336 = getelementptr i8, ptr %t290, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t336, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t337 = add i32 0, 1
  %t340 = icmp sge i32 %t337, 1
  %t341 = icmp sle i32 %t337, 2147483647
  %t342 = and i1 %t340, %t341
  br i1 %t342, label %L763, label %L762, !prof !1
L762:
  %t343 = ptrtoint ptr @__exc.constraint_error to i64
  %t344 = inttoptr i64 %t343 to ptr
  store ptr %t344, ptr @__current_exception  ; bound check
  %t345 = load ptr, ptr @__pending_detail
  store ptr %t345, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L763:
  %t346 = getelementptr i8, ptr %t290, i64 6  ; First_Field default
  store i32 %t337, ptr %t346
  %t347 = add i32 0, 0
  %t350 = icmp sge i32 %t347, 0
  %t351 = icmp sle i32 %t347, 2147483647
  %t352 = and i1 %t350, %t351
  br i1 %t352, label %L765, label %L764, !prof !1
L764:
  %t353 = ptrtoint ptr @__exc.constraint_error to i64
  %t354 = inttoptr i64 %t353 to ptr
  store ptr %t354, ptr @__current_exception  ; bound check
  %t355 = load ptr, ptr @__pending_detail
  store ptr %t355, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L765:
  %t356 = getelementptr i8, ptr %t290, i64 10  ; Row_Count default
  store i32 %t347, ptr %t356
  %t357 = add i32 0, 0
  %t360 = icmp sge i32 %t357, 0
  %t361 = icmp sle i32 %t357, 2147483647
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L767, label %L766, !prof !1
L766:
  %t363 = ptrtoint ptr @__exc.constraint_error to i64
  %t364 = inttoptr i64 %t363 to ptr
  store ptr %t364, ptr @__current_exception  ; bound check
  %t365 = load ptr, ptr @__pending_detail
  store ptr %t365, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L767:
  %t366 = getelementptr i8, ptr %t290, i64 14  ; Column_Count default
  store i32 %t357, ptr %t366
  %t367 = add i32 0, 0
  %t370 = icmp sge i32 %t367, 0
  %t371 = icmp sle i32 %t367, 2147483647
  %t372 = and i1 %t370, %t371
  br i1 %t372, label %L769, label %L768, !prof !1
L768:
  %t373 = ptrtoint ptr @__exc.constraint_error to i64
  %t374 = inttoptr i64 %t373 to ptr
  store ptr %t374, ptr @__current_exception  ; bound check
  %t375 = load ptr, ptr @__pending_detail
  store ptr %t375, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L769:
  %t376 = getelementptr i8, ptr %t290, i64 18  ; Affected_Rows default
  store i32 %t367, ptr %t376
  %t377 = add i32 0, 0
  %t380 = icmp sge i32 %t377, 0
  %t381 = icmp sle i32 %t377, 2147483647
  %t382 = and i1 %t380, %t381
  br i1 %t382, label %L771, label %L770, !prof !1
L770:
  %t383 = ptrtoint ptr @__exc.constraint_error to i64
  %t384 = inttoptr i64 %t383 to ptr
  store ptr %t384, ptr @__current_exception  ; bound check
  %t385 = load ptr, ptr @__pending_detail
  store ptr %t385, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L771:
  %t386 = getelementptr i8, ptr %t290, i64 22  ; First_Name default
  store i32 %t377, ptr %t386
  %t388 = getelementptr i8, ptr %t290, i64 26  ; As_Text default
  store i8 0, ptr %t388
  ; [note_routes.adb:258:10]
  ; CALL Parse_Json
  ; apply Parse_Json (procedure)
  invoke void @sparrow__http__requests__parse_json_s2794339464(ptr %request_s15469, ptr %fields_s15472, ptr @sparrow__json__default_options)
          to label %L772 unwind label %L717
L772:
  %t394 = load i64, ptr %t59
  %t395 = trunc i64 %t394 to i32
  %t396 = load i64, ptr %t69
  %t397 = getelementptr i8, ptr %fields_s15472, i64 %t396  ; placed field
  %t398 = load i32, ptr %t397  ; .Node_Capacity
  %t399 = icmp eq i32 %t398, %t395
  br i1 %t399, label %L774, label %L773, !prof !1
L773:
  %t400 = ptrtoint ptr @__exc.constraint_error to i64
  %t401 = inttoptr i64 %t400 to ptr
  store ptr %t401, ptr @__current_exception  ; discriminant check failed
  %t402 = load ptr, ptr @__pending_detail
  store ptr %t402, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L774:
  %t403 = load i64, ptr %t64
  %t404 = trunc i64 %t403 to i32
  %t405 = load i64, ptr %t73
  %t406 = getelementptr i8, ptr %fields_s15472, i64 %t405  ; placed field
  %t407 = load i32, ptr %t406  ; .Text_Capacity
  %t408 = icmp eq i32 %t407, %t404
  br i1 %t408, label %L776, label %L775, !prof !1
L775:
  %t409 = ptrtoint ptr @__exc.constraint_error to i64
  %t410 = inttoptr i64 %t409 to ptr
  store ptr %t410, ptr @__current_exception  ; discriminant check failed
  %t411 = load ptr, ptr @__pending_detail
  store ptr %t411, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L776:
  ; [note_routes.adb:259:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Valid (function)
  %t413 = invoke i8 @sparrow__json__is_valid_s2705485922(ptr %fields_s15472)
          to label %L778 unwind label %L717
L778:
  %t415 = icmp ne i8 %t413, 0
  %t416 = xor i1 %t415, 1
  %t414 = zext i1 %t416 to i8
  %t417 = icmp ne i8 %t414, 0
  br label %Lorelse_check781
Lorelse_check781:
  br i1 %t417, label %Lorelse_done780, label %Lorelse_right779
Lorelse_right779:
  ; apply Problem (function)
  %t419 = load {ptr, ptr}, ptr @note_routes__note_rules
  %t421 = invoke {ptr, ptr} @sparrow__json__problem_s3900233084(ptr %fields_s15472, {ptr, ptr} %t419, i32 1)
          to label %L782 unwind label %L717
L782:
  %t422 = getelementptr [0 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.423 = insertvalue {ptr, ptr} undef, ptr %t422, 0
  %fat.424 = insertvalue {ptr, ptr} %fat.data.423, ptr @.bnd39, 1
  %a.bounds.425 = extractvalue {ptr, ptr} %t421, 1
  %a1.first.addr.426 = getelementptr inbounds i32, ptr %a.bounds.425, i32 0
  %a1.first.427 = load i32, ptr %a1.first.addr.426
  %a1.last.addr.428 = getelementptr inbounds i32, ptr %a.bounds.425, i32 1
  %a1.last.429 = load i32, ptr %a1.last.addr.428
  %t430 = sext i32 %a1.first.427 to i64
  %t431 = sext i32 %a1.last.429 to i64
  %t432 = sub i64 %t431, %t430
  %t433 = add i64 %t432, 1
  %t434 = icmp sgt i64 %t430, %t431
  %t435 = select i1 %t434, i64 0, i64 %t433
  %a.bounds.436 = extractvalue {ptr, ptr} %fat.424, 1
  %a1.first.addr.437 = getelementptr inbounds i32, ptr %a.bounds.436, i32 0
  %a1.first.438 = load i32, ptr %a1.first.addr.437
  %a1.last.addr.439 = getelementptr inbounds i32, ptr %a.bounds.436, i32 1
  %a1.last.440 = load i32, ptr %a1.last.addr.439
  %t441 = sext i32 %a1.first.438 to i64
  %t442 = sext i32 %a1.last.440 to i64
  %t443 = sub i64 %t442, %t441
  %t444 = add i64 %t443, 1
  %t445 = icmp sgt i64 %t441, %t442
  %t446 = select i1 %t445, i64 0, i64 %t444
  %t447 = icmp eq i64 %t435, %t446
  %a.data.448 = extractvalue {ptr, ptr} %t421, 0
  %a.data.449 = extractvalue {ptr, ptr} %fat.424, 0
  %t450 = icmp eq i64 %t435, 0
  %t451 = icmp eq i64 %t446, 0
  %t452 = and i1 %t450, %t451
  store i1 %t447, ptr %t453
  br i1 %t447, label %L783, label %L784
L783:
  %t454 = invoke i32 @memcmp (ptr %a.data.448, ptr %a.data.449, i64 %t435)
          to label %L785 unwind label %L717
L785:
  %t455 = icmp eq i32 %t454, 0
  store i1 %t455, ptr %t453
  br label %L784
L784:
  %t456 = load i1, ptr %t453
  %t457 = or i1 %t452, %t456
  %t458 = xor i1 %t457, 1
  %t459 = zext i1 %t458 to i8
  %t460 = icmp ne i8 %t459, 0
  br label %Lorelse_merge786
Lorelse_merge786:
  br label %Lorelse_done780
Lorelse_done780:
  %t461 = phi i1 [ true, %Lorelse_check781 ], [ %t460, %Lorelse_merge786 ]
  %t462 = zext i1 %t461 to i8
  %t463 = icmp ne i8 %t462, 0
  br i1 %t463, label %L787, label %L788  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L787:
  ; [note_routes.adb:260:13]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  ; [note_routes.adb:261:26]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Valid (function)
  %t467 = invoke i8 @sparrow__json__is_valid_s2705485922(ptr %fields_s15472)
          to label %L790 unwind label %L717
L790:
  %t468 = icmp ne i8 %t467, 0
  br i1 %t468, label %L791, label %L792  ; IF expression condition
L791:
  ; apply Problem (function)
  %t470 = load {ptr, ptr}, ptr @note_routes__note_rules
  %t472 = invoke {ptr, ptr} @sparrow__json__problem_s3900233084(ptr %fields_s15472, {ptr, ptr} %t470, i32 1)
          to label %L793 unwind label %L717
L793:
  br label %L794
L794:
  br label %L789
L792:
  %t473 = getelementptr [20 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.474 = insertvalue {ptr, ptr} undef, ptr %t473, 0
  %fat.475 = insertvalue {ptr, ptr} %fat.data.474, ptr @.bnd40, 1
  br label %L795
L795:
  br label %L789
L789:
  %t476 = phi {ptr, ptr} [ %t472, %L794 ], [ %fat.475, %L795 ]
  invoke void @note_routes__send_error_s3479104604(ptr %response_s15470, i16 422, {ptr, ptr} %t476)
          to label %L796 unwind label %L717
L796:
  ; [note_routes.adb:262:13]
  ; RETURN from Create
  %t477 = call ptr @__ada_master_current()
  store ptr %t477, ptr %t478
  br label %L797
L799:
  %t479 = load ptr, ptr %t478
  call void @__ada_master_unwind(ptr %t479)
  br label %L798
L797:
  br label %L801
L801:
  %t480 = load i32, ptr %t52
  switch i32 %t480, label %L802 [ i32 1, label %L803 ]
L803:
  store i32 0, ptr %t52
  %t481 = load ptr, ptr %t288
  %t482 = icmp ne ptr %t481, null
  br i1 %t482, label %L804, label %L801
L804:
  store ptr null, ptr %t288
  invoke void @sparrow__json__document.finalize(ptr %t481)
          to label %L805 unwind label %L800
L805:
  br label %L801
L800:
  %t483 = landingpad { ptr, i32 }
          cleanup
  br label %L799
L798:
  store i8 1, ptr @__finalize_failed
  br label %L801
L802:
  %t484 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t485 = icmp ne i8 %t484, 0
  br i1 %t485, label %L806, label %L807, !prof !0
L806:
  %t486 = ptrtoint ptr @__exc.program_error to i64
  %t487 = inttoptr i64 %t486 to ptr
  store ptr %t487, ptr @__current_exception  ; a Finalize propagated an exception
  %t488 = load ptr, ptr @__pending_detail
  store ptr %t488, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L807:
  %ss.mark.held.489 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.489)  ; leaving every secondary stack master
  ret void
L788:
  br label %L777
  ; -- END IF
L777:
  ; [note_routes.adb:264:10]
  ; ASSIGN Db :=
  ; apply Database (function)
  %t491 = invoke ptr @note_routes__database_s2452536810(ptr %request_s15469)
          to label %L808 unwind label %L717
L808:
  store ptr %t491, ptr %db_s15473  ; assignment
  store i32 0, ptr %t493
  %t494 = call ptr @__ada_master_current()
  store ptr %t494, ptr %t495
  br label %L809
L811:
  %t496 = load ptr, ptr %t495
  call void @__ada_master_unwind(ptr %t496)
  br label %L810
L809:
  ; [note_routes.adb:265:10]
  ; CALL Query
  ; apply Query (procedure)
  %t497 = load ptr, ptr %db_s15473
  %t498 = icmp eq ptr %t497, null
  br i1 %t498, label %L813, label %L814, !prof !0
L813:
  %t499 = ptrtoint ptr @__exc.constraint_error to i64
  %t500 = inttoptr i64 %t499 to ptr
  store ptr %t500, ptr @__current_exception  ; access check (null dereference)
  %t501 = load ptr, ptr @__pending_detail
  store ptr %t501, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L811
L814:
  %t502 = load ptr, ptr @note_routes__add_note  ; storage of a record sized by its discriminants
  ; apply Str_UTF8 (type conversion)
  %t504 = load {ptr, ptr}, ptr %user_s15471
  %a.bounds.505 = extractvalue {ptr, ptr} %t504, 1
  %a1.first.addr.506 = getelementptr inbounds i32, ptr %a.bounds.505, i32 0
  %a1.first.507 = load i32, ptr %a1.first.addr.506
  %a1.last.addr.508 = getelementptr inbounds i32, ptr %a.bounds.505, i32 1
  %a1.last.509 = load i32, ptr %a1.last.addr.508
  %t512 = icmp sle i32 %a1.first.507, %a1.last.509
  %t513 = icmp slt i32 %a1.first.507, 1
  %t514 = icmp sgt i32 %a1.first.507, 2147483647
  %t515 = or i1 %t513, %t514  ; low bound outside index subtype
  %t516 = icmp slt i32 %a1.last.509, 1
  %t517 = icmp sgt i32 %a1.last.509, 2147483647
  %t518 = or i1 %t516, %t517  ; high bound outside index subtype
  %t519 = or i1 %t515, %t518
  %t520 = and i1 %t512, %t519  ; non-null dim bound outside index subtype
  br i1 %t520, label %L815, label %L816, !prof !0
L815:
  %t521 = ptrtoint ptr @__exc.constraint_error to i64
  %t522 = inttoptr i64 %t521 to ptr
  store ptr %t522, ptr @__current_exception  ; array bound outside target index subtype
  %t523 = load ptr, ptr @__pending_detail
  store ptr %t523, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L811
L816:
  %t524 = invoke ptr @sparrow__postgres__queries___2b_s3969984844({ptr, ptr} %t504)
          to label %L817 unwind label %L812
L817:
  store ptr %t524, ptr %t525
  store i32 1, ptr %t493
  %t526 = getelementptr i8, ptr %t503, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t526, ptr %t524, i64 42, i1 false)
  store ptr null, ptr %t525
  store i32 0, ptr %t493
  ; apply Text (function)
  %t528 = getelementptr [4 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.529 = insertvalue {ptr, ptr} undef, ptr %t528, 0
  %fat.530 = insertvalue {ptr, ptr} %fat.data.529, ptr @.bnd41, 1
  %t531 = getelementptr [0 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.532 = insertvalue {ptr, ptr} undef, ptr %t531, 0
  %fat.533 = insertvalue {ptr, ptr} %fat.data.532, ptr @.bnd42, 1
  %t535 = invoke {ptr, ptr} @sparrow__json__text_s4063376488(ptr %fields_s15472, {ptr, ptr} %fat.530, {ptr, ptr} %fat.533, i32 1)
          to label %L818 unwind label %L812
L818:
  %t536 = invoke ptr @sparrow__postgres__queries___2b_s3969984844({ptr, ptr} %t535)
          to label %L819 unwind label %L812
L819:
  store ptr %t536, ptr %t537
  store i32 1, ptr %t493
  %t538 = getelementptr i8, ptr %t503, i64 42
  call void @llvm.memcpy.p0.p0.i64(ptr %t538, ptr %t536, i64 42, i1 false)
  store ptr null, ptr %t537
  store i32 0, ptr %t493
  %a1.first.addr.542 = getelementptr inbounds i32, ptr %a.bounds.slot.541, i32 0
  store i32 1, ptr %a1.first.addr.542
  %a1.last.addr.543 = getelementptr inbounds i32, ptr %a.bounds.slot.541, i32 1
  store i32 2, ptr %a1.last.addr.543
  %fat.data.544 = insertvalue {ptr, ptr} undef, ptr %t503, 0
  %fat.545 = insertvalue {ptr, ptr} %fat.data.544, ptr %a.bounds.slot.541, 1
  %a.bounds.546 = extractvalue {ptr, ptr} %fat.545, 1
  %a1.first.addr.547 = getelementptr inbounds i32, ptr %a.bounds.546, i32 0
  %a1.first.548 = load i32, ptr %a1.first.addr.547
  %a1.last.addr.549 = getelementptr inbounds i32, ptr %a.bounds.546, i32 1
  %a1.last.550 = load i32, ptr %a1.last.addr.549
  %t551 = sext i32 %a1.first.548 to i64
  %t552 = sext i32 %a1.last.550 to i64
  %t553 = sub i64 %t552, %t551
  %t554 = add i64 %t553, 1
  %t555 = icmp sgt i64 %t551, %t552
  %t556 = select i1 %t555, i64 0, i64 %t554
  store ptr %t503, ptr %t557
  store i64 %t556, ptr %t558
  store i32 1, ptr %t493
  invoke void @sparrow__postgres__queries__query_s4166428619(ptr %t497, ptr %t502, {ptr, ptr} %fat.545, ptr %result_s15474)
          to label %L820 unwind label %L812
L820:
  br label %L821
L812:
  %t560 = landingpad { ptr, i32 }
          cleanup
  br label %L811
L810:
  %t561 = call i64 @__ada_current_exception()
  %t562 = load ptr, ptr @__reported_detail
  %t563 = call ptr @__ada_master_current()
  store ptr %t563, ptr %t564
  br label %L822
L824:
  %t565 = load ptr, ptr %t564
  call void @__ada_master_unwind(ptr %t565)
  br label %L823
L822:
  br label %L826
L826:
  %t566 = load i32, ptr %t493
  switch i32 %t566, label %L827 [ i32 1, label %L828 ]
L828:
  store i32 0, ptr %t493
  %t567 = load ptr, ptr %t557
  %t568 = icmp ne ptr %t567, null
  br i1 %t568, label %L829, label %L826
L829:
  store ptr null, ptr %t557
  %t569 = load i64, ptr %t558
  %t573 = sub i64 %t569, 1
  %t574 = icmp eq i64 %t569, 0
  br i1 %t574, label %L833, label %L830, !prof !5  ; -> loop.exit / loop.init
L830:
  store i64 %t573, ptr %t572
  %iteration.mark.575 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L831
L831:
  %t576 = load i64, ptr %t572
  %t577 = mul i64 %t576, 42
  %t578 = getelementptr i8, ptr %t567, i64 %t577
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t578)
          to label %L834 unwind label %L825
L834:
  br label %L832
L832:
  %t579 = icmp eq i64 %t576, 0
  br i1 %t579, label %L833, label %L835  ; -> loop.exit / loop.inc
L835:
  %t580 = sub nuw i64 %t576, 1
  store i64 %t580, ptr %t572
  br label %L831
L833:
  br label %L826
L825:
  %t581 = landingpad { ptr, i32 }
          cleanup
  br label %L824
L823:
  store i8 1, ptr @__finalize_failed
  br label %L826
L827:
  %t582 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t583 = icmp ne i8 %t582, 0
  br i1 %t583, label %L836, label %L837, !prof !0
L836:
  %t584 = ptrtoint ptr @__exc.program_error to i64
  %t585 = inttoptr i64 %t584 to ptr
  store ptr %t585, ptr @__current_exception  ; a Finalize propagated an exception
  %t586 = load ptr, ptr @__pending_detail
  store ptr %t586, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L837:
  store ptr %t562, ptr @__pending_detail  ; its message goes on too
  %t587 = inttoptr i64 %t561 to ptr
  store ptr %t587, ptr @__current_exception  ; propagates after finalization
  %t588 = load ptr, ptr @__pending_detail
  store ptr %t588, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L821:
  %t589 = call ptr @__ada_master_current()
  store ptr %t589, ptr %t590
  br label %L838
L840:
  %t591 = load ptr, ptr %t590
  call void @__ada_master_unwind(ptr %t591)
  br label %L839
L838:
  br label %L842
L842:
  %t592 = load i32, ptr %t493
  switch i32 %t592, label %L843 [ i32 1, label %L844 ]
L844:
  store i32 0, ptr %t493
  %t593 = load ptr, ptr %t557
  %t594 = icmp ne ptr %t593, null
  br i1 %t594, label %L845, label %L842
L845:
  store ptr null, ptr %t557
  %t595 = load i64, ptr %t558
  %t599 = sub i64 %t595, 1
  %t600 = icmp eq i64 %t595, 0
  br i1 %t600, label %L849, label %L846, !prof !5  ; -> loop.exit / loop.init
L846:
  store i64 %t599, ptr %t598
  %iteration.mark.601 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L847
L847:
  %t602 = load i64, ptr %t598
  %t603 = mul i64 %t602, 42
  %t604 = getelementptr i8, ptr %t593, i64 %t603
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t604)
          to label %L850 unwind label %L841
L850:
  br label %L848
L848:
  %t605 = icmp eq i64 %t602, 0
  br i1 %t605, label %L849, label %L851  ; -> loop.exit / loop.inc
L851:
  %t606 = sub nuw i64 %t602, 1
  store i64 %t606, ptr %t598
  br label %L847
L849:
  br label %L842
L841:
  %t607 = landingpad { ptr, i32 }
          cleanup
  br label %L840
L839:
  store i8 1, ptr @__finalize_failed
  br label %L842
L843:
  %t608 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t609 = icmp ne i8 %t608, 0
  br i1 %t609, label %L852, label %L853, !prof !0
L852:
  %t610 = ptrtoint ptr @__exc.program_error to i64
  %t611 = inttoptr i64 %t610 to ptr
  store ptr %t611, ptr @__current_exception  ; a Finalize propagated an exception
  %t612 = load ptr, ptr @__pending_detail
  store ptr %t612, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L716
L853:
  ; [note_routes.adb:266:10]
  ; CALL Send_Note
  ; apply Send_Note (procedure)
  %t614 = load ptr, ptr %db_s15473
  invoke void @note_routes__send_note_s2228705186(ptr %response_s15470, ptr %t614, ptr %result_s15474, i16 201)
          to label %L854 unwind label %L717
L854:
  br label %L855
L717:
  %t617 = landingpad { ptr, i32 }
          cleanup
  br label %L716
L715:
  %t618 = call i64 @__ada_current_exception()
  %t619 = load ptr, ptr @__reported_detail
  %t620 = call ptr @__ada_master_current()
  store ptr %t620, ptr %t621
  br label %L856
L858:
  %t622 = load ptr, ptr %t621
  call void @__ada_master_unwind(ptr %t622)
  br label %L857
L856:
  br label %L860
L860:
  %t623 = load i32, ptr %t52
  switch i32 %t623, label %L861 [ i32 1, label %L862 ]
L862:
  store i32 0, ptr %t52
  %t624 = load ptr, ptr %t288
  %t625 = icmp ne ptr %t624, null
  br i1 %t625, label %L863, label %L860
L863:
  store ptr null, ptr %t288
  invoke void @sparrow__json__document.finalize(ptr %t624)
          to label %L864 unwind label %L859
L864:
  br label %L860
L859:
  %t626 = landingpad { ptr, i32 }
          cleanup
  br label %L858
L857:
  store i8 1, ptr @__finalize_failed
  br label %L860
L861:
  %t627 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t628 = icmp ne i8 %t627, 0
  br i1 %t628, label %L865, label %L866, !prof !0
L865:
  br label %L867
L867:
  %t629 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t629)  ; a Finalize propagated an exception
  unreachable
L866:
  store ptr %t619, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t618)  ; propagates after finalization
  unreachable
L855:
  %t630 = call ptr @__ada_master_current()
  store ptr %t630, ptr %t631
  br label %L868
L870:
  %t632 = load ptr, ptr %t631
  call void @__ada_master_unwind(ptr %t632)
  br label %L869
L868:
  br label %L872
L872:
  %t633 = load i32, ptr %t52
  switch i32 %t633, label %L873 [ i32 1, label %L874 ]
L874:
  store i32 0, ptr %t52
  %t634 = load ptr, ptr %t288
  %t635 = icmp ne ptr %t634, null
  br i1 %t635, label %L875, label %L872
L875:
  store ptr null, ptr %t288
  invoke void @sparrow__json__document.finalize(ptr %t634)
          to label %L876 unwind label %L871
L876:
  br label %L872
L871:
  %t636 = landingpad { ptr, i32 }
          cleanup
  br label %L870
L869:
  store i8 1, ptr @__finalize_failed
  br label %L872
L873:
  %t637 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t638 = icmp ne i8 %t637, 0
  br i1 %t638, label %L877, label %L878, !prof !0
L877:
  br label %L867  ; a Finalize propagated an exception
L878:
  %ss.mark.held.639 = load { ptr, i64, i64 }, ptr %ss.mark.50
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.639)  ; secondary stack master left
  %ss.mark.held.640 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.640)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Show
  ; [note_routes.adb:270:4]
; ============================================================
define void @note_routes__show_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %user_s15477 = alloca {ptr, ptr}
  %t42 = alloca i1  ; whether the elements agree
  %ss.mark.50 = alloca { ptr, i64, i64 }
  %db_s15478 = alloca ptr, align 8
  %result_s15479 = alloca [27 x i8], align 8  ; record type
  %t136 = alloca i32  ; finalization cursor
  %t138 = alloca ptr
  %t146 = alloca [84 x i8]  ; array aggregate (composite elems)
  %t168 = alloca ptr  ; anonymous object
  store ptr null, ptr %t168
  %t178 = alloca ptr  ; anonymous object
  store ptr null, ptr %t178
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t198 = alloca ptr  ; anonymous object
  store ptr null, ptr %t198
  %t199 = alloca i64  ; anonymous element count
  %t205 = alloca ptr
  %t213 = alloca i64  ; element index
  %t227 = alloca ptr
  %t235 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L880, label %L879, !prof !1  ; stack extent probe
L879:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L880
L880:
  %request_s15475 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15476 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [note_routes.adb:271:7]
  ; CONST User : {ptr, ptr}
  ; apply Caller (function)
  %t9 = call {ptr, ptr} @note_routes__caller_s4143826191(ptr %request_s15475, ptr %response_s15476)
  store {ptr, ptr} %t9, ptr %user_s15477  ; the object IS the result
  ; [note_routes.adb:273:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %user_s15477
  %t11 = getelementptr [0 x i8], ptr @.str42, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd43, 1
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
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
  %a.bounds.25 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = icmp eq i64 %t24, %t35
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.data.38 = extractvalue {ptr, ptr} %fat, 0
  %t39 = icmp eq i64 %t24, 0
  %t40 = icmp eq i64 %t35, 0
  %t41 = and i1 %t39, %t40
  store i1 %t36, ptr %t42
  br i1 %t36, label %L882, label %L883
L882:
  %t43 = call i32 @memcmp (ptr %a.data, ptr %a.data.38, i64 %t24)
  %t44 = icmp eq i32 %t43, 0
  store i1 %t44, ptr %t42
  br label %L883
L883:
  %t45 = load i1, ptr %t42
  %t46 = or i1 %t41, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L884, label %L885  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L884:
  ; [note_routes.adb:274:10]
  ; RETURN from Show
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L885:
  br label %L881
  ; -- END IF
L881:
  ; [note_routes.adb:276:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.51 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.51, ptr %ss.mark.50
  ; [note_routes.adb:277:10]
  ; CONST Db : ptr
  ; apply Database (function)
  %t53 = call ptr @note_routes__database_s2452536810(ptr %request_s15475)
  store ptr %t53, ptr %db_s15478
  ; [note_routes.adb:278:10]
  ; VAR Result : ptr
  %t54 = getelementptr i8, ptr %result_s15479, i64 0
  call void @llvm.memset.p0.i64(ptr %t54, i8 0, i64 27, i1 false)  ; cleared
  %t55 = getelementptr i8, ptr %result_s15479, i64 0
  %t57 = getelementptr i8, ptr %t55, i64 0  ; Succeeded default
  store i8 0, ptr %t57
  %t61 = sext i32 1 to i64
  %t62 = sext i32 5 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t69 = sext i32 1 to i64
  %t70 = sext i32 5 to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = sext i32 1 to i64
  %t76 = sext i32 5 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = sext i32 1 to i64
  %t82 = sext i32 5 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = icmp ne i64 %t80, 0
  %t88 = icmp ne i64 %t66, 0
  %t89 = or i1 %t87, %t88
  %t90 = icmp ne i64 %t74, %t86
  %t91 = and i1 %t90, %t89
  br i1 %t91, label %L886, label %L887, !prof !0
L886:
  br label %L888
L888:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t92)  ; length check failed
  unreachable
L887:
  %t95 = icmp ne i32 1, 1
  br i1 %t95, label %L889, label %L890, !prof !0
L889:
  br label %L888  ; record component array default does not slide
L890:
  %t96 = getelementptr i8, ptr %t55, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t96, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t97 = add i32 0, 1
  %t100 = icmp sge i32 %t97, 1
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L892, label %L891, !prof !1
L891:
  br label %L888  ; bound check
L892:
  %t103 = getelementptr i8, ptr %t55, i64 6  ; First_Field default
  store i32 %t97, ptr %t103
  %t104 = add i32 0, 0
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L894, label %L893, !prof !1
L893:
  br label %L888  ; bound check
L894:
  %t110 = getelementptr i8, ptr %t55, i64 10  ; Row_Count default
  store i32 %t104, ptr %t110
  %t111 = add i32 0, 0
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L896, label %L895, !prof !1
L895:
  br label %L888  ; bound check
L896:
  %t117 = getelementptr i8, ptr %t55, i64 14  ; Column_Count default
  store i32 %t111, ptr %t117
  %t118 = add i32 0, 0
  %t121 = icmp sge i32 %t118, 0
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L898, label %L897, !prof !1
L897:
  br label %L888  ; bound check
L898:
  %t124 = getelementptr i8, ptr %t55, i64 18  ; Affected_Rows default
  store i32 %t118, ptr %t124
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L900, label %L899, !prof !1
L899:
  br label %L888  ; bound check
L900:
  %t131 = getelementptr i8, ptr %t55, i64 22  ; First_Name default
  store i32 %t125, ptr %t131
  %t133 = getelementptr i8, ptr %t55, i64 26  ; As_Text default
  store i8 0, ptr %t133
  store i32 0, ptr %t136
  %t137 = call ptr @__ada_master_current()
  store ptr %t137, ptr %t138
  br label %L901
L903:
  %t139 = load ptr, ptr %t138
  call void @__ada_master_unwind(ptr %t139)
  br label %L902
L901:
  ; [note_routes.adb:280:10]
  ; CALL Query
  ; apply Query (procedure)
  %t140 = load ptr, ptr %db_s15478
  %t141 = icmp eq ptr %t140, null
  br i1 %t141, label %L905, label %L906, !prof !0
L905:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; access check (null dereference)
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L903
L906:
  %t145 = load ptr, ptr @note_routes__find_note  ; storage of a record sized by its discriminants
  ; apply Str_UTF8 (type conversion)
  %t147 = load {ptr, ptr}, ptr %user_s15477
  %a.bounds.148 = extractvalue {ptr, ptr} %t147, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t155 = icmp sle i32 %a1.first.150, %a1.last.152
  %t156 = icmp slt i32 %a1.first.150, 1
  %t157 = icmp sgt i32 %a1.first.150, 2147483647
  %t158 = or i1 %t156, %t157  ; low bound outside index subtype
  %t159 = icmp slt i32 %a1.last.152, 1
  %t160 = icmp sgt i32 %a1.last.152, 2147483647
  %t161 = or i1 %t159, %t160  ; high bound outside index subtype
  %t162 = or i1 %t158, %t161
  %t163 = and i1 %t155, %t162  ; non-null dim bound outside index subtype
  br i1 %t163, label %L907, label %L908, !prof !0
L907:
  %t164 = ptrtoint ptr @__exc.constraint_error to i64
  %t165 = inttoptr i64 %t164 to ptr
  store ptr %t165, ptr @__current_exception  ; array bound outside target index subtype
  %t166 = load ptr, ptr @__pending_detail
  store ptr %t166, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L903
L908:
  %t167 = invoke ptr @sparrow__postgres__queries___2b_s3969984844({ptr, ptr} %t147)
          to label %L909 unwind label %L904
L909:
  store ptr %t167, ptr %t168
  store i32 1, ptr %t136
  %t169 = getelementptr i8, ptr %t146, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t169, ptr %t167, i64 42, i1 false)
  store ptr null, ptr %t168
  store i32 0, ptr %t136
  ; apply Integer_Parameter (function)
  %t171 = getelementptr [2 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd44, 1
  %t174 = add i32 0, 0
  %t175 = sext i32 %t174 to i64
  %t176 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s15475, {ptr, ptr} %fat.173, i64 %t175)
          to label %L910 unwind label %L904
L910:
  %t177 = invoke ptr @sparrow__postgres__queries___2b_s3941850523(i64 %t176)
          to label %L911 unwind label %L904
L911:
  store ptr %t177, ptr %t178
  store i32 1, ptr %t136
  %t179 = getelementptr i8, ptr %t146, i64 42
  call void @llvm.memcpy.p0.p0.i64(ptr %t179, ptr %t177, i64 42, i1 false)
  store ptr null, ptr %t178
  store i32 0, ptr %t136
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.183
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 2, ptr %a1.last.addr.184
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t146, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr %a.bounds.slot, 1
  %a.bounds.187 = extractvalue {ptr, ptr} %fat.186, 1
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
  store ptr %t146, ptr %t198
  store i64 %t197, ptr %t199
  store i32 1, ptr %t136
  invoke void @sparrow__postgres__queries__query_s4166428619(ptr %t140, ptr %t145, {ptr, ptr} %fat.186, ptr %result_s15479)
          to label %L912 unwind label %L904
L912:
  br label %L913
L904:
  %t201 = landingpad { ptr, i32 }
          cleanup
  br label %L903
L902:
  %t202 = call i64 @__ada_current_exception()
  %t203 = load ptr, ptr @__reported_detail
  %t204 = call ptr @__ada_master_current()
  store ptr %t204, ptr %t205
  br label %L914
L916:
  %t206 = load ptr, ptr %t205
  call void @__ada_master_unwind(ptr %t206)
  br label %L915
L914:
  br label %L918
L918:
  %t207 = load i32, ptr %t136
  switch i32 %t207, label %L919 [ i32 1, label %L920 ]
L920:
  store i32 0, ptr %t136
  %t208 = load ptr, ptr %t198
  %t209 = icmp ne ptr %t208, null
  br i1 %t209, label %L921, label %L918
L921:
  store ptr null, ptr %t198
  %t210 = load i64, ptr %t199
  %t214 = sub i64 %t210, 1
  %t215 = icmp eq i64 %t210, 0
  br i1 %t215, label %L925, label %L922, !prof !5  ; -> loop.exit / loop.init
L922:
  store i64 %t214, ptr %t213
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L923
L923:
  %t217 = load i64, ptr %t213
  %t218 = mul i64 %t217, 42
  %t219 = getelementptr i8, ptr %t208, i64 %t218
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t219)
          to label %L926 unwind label %L917
L926:
  br label %L924
L924:
  %t220 = icmp eq i64 %t217, 0
  br i1 %t220, label %L925, label %L927  ; -> loop.exit / loop.inc
L927:
  %t221 = sub nuw i64 %t217, 1
  store i64 %t221, ptr %t213
  br label %L923
L925:
  br label %L918
L917:
  %t222 = landingpad { ptr, i32 }
          cleanup
  br label %L916
L915:
  store i8 1, ptr @__finalize_failed
  br label %L918
L919:
  %t223 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t224 = icmp ne i8 %t223, 0
  br i1 %t224, label %L928, label %L929, !prof !0
L928:
  br label %L930
L930:
  %t225 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t225)  ; a Finalize propagated an exception
  unreachable
L929:
  store ptr %t203, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t202)  ; propagates after finalization
  unreachable
L913:
  %t226 = call ptr @__ada_master_current()
  store ptr %t226, ptr %t227
  br label %L931
L933:
  %t228 = load ptr, ptr %t227
  call void @__ada_master_unwind(ptr %t228)
  br label %L932
L931:
  br label %L935
L935:
  %t229 = load i32, ptr %t136
  switch i32 %t229, label %L936 [ i32 1, label %L937 ]
L937:
  store i32 0, ptr %t136
  %t230 = load ptr, ptr %t198
  %t231 = icmp ne ptr %t230, null
  br i1 %t231, label %L938, label %L935
L938:
  store ptr null, ptr %t198
  %t232 = load i64, ptr %t199
  %t236 = sub i64 %t232, 1
  %t237 = icmp eq i64 %t232, 0
  br i1 %t237, label %L942, label %L939, !prof !5  ; -> loop.exit / loop.init
L939:
  store i64 %t236, ptr %t235
  %iteration.mark.238 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L940
L940:
  %t239 = load i64, ptr %t235
  %t240 = mul i64 %t239, 42
  %t241 = getelementptr i8, ptr %t230, i64 %t240
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t241)
          to label %L943 unwind label %L934
L943:
  br label %L941
L941:
  %t242 = icmp eq i64 %t239, 0
  br i1 %t242, label %L942, label %L944  ; -> loop.exit / loop.inc
L944:
  %t243 = sub nuw i64 %t239, 1
  store i64 %t243, ptr %t235
  br label %L940
L942:
  br label %L935
L934:
  %t244 = landingpad { ptr, i32 }
          cleanup
  br label %L933
L932:
  store i8 1, ptr @__finalize_failed
  br label %L935
L936:
  %t245 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t246 = icmp ne i8 %t245, 0
  br i1 %t246, label %L945, label %L946, !prof !0
L945:
  br label %L930  ; a Finalize propagated an exception
L946:
  ; [note_routes.adb:281:10]
  ; CALL Send_Note
  ; apply Send_Note (procedure)
  %t248 = load ptr, ptr %db_s15478
  call void @note_routes__send_note_s2228705186(ptr %response_s15476, ptr %t248, ptr %result_s15479, i16 200)
  %ss.mark.held.251 = load { ptr, i64, i64 }, ptr %ss.mark.50
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.251)  ; secondary stack master left
  %ss.mark.held.252 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.252)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Remove
  ; [note_routes.adb:285:4]
; ============================================================
define void @note_routes__remove_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %user_s15482 = alloca {ptr, ptr}
  %t42 = alloca i1  ; whether the elements agree
  %ss.mark.50 = alloca { ptr, i64, i64 }
  %db_s15483 = alloca ptr, align 8
  %result_s15484 = alloca [27 x i8], align 8  ; record type
  %t136 = alloca i32  ; finalization cursor
  %t138 = alloca ptr
  %t146 = alloca [84 x i8]  ; array aggregate (composite elems)
  %t168 = alloca ptr  ; anonymous object
  store ptr null, ptr %t168
  %t178 = alloca ptr  ; anonymous object
  store ptr null, ptr %t178
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t198 = alloca ptr  ; anonymous object
  store ptr null, ptr %t198
  %t199 = alloca i64  ; anonymous element count
  %t205 = alloca ptr
  %t213 = alloca i64  ; element index
  %t227 = alloca ptr
  %t235 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L948, label %L947, !prof !1  ; stack extent probe
L947:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L948
L948:
  %request_s15480 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15481 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [note_routes.adb:286:7]
  ; CONST User : {ptr, ptr}
  ; apply Caller (function)
  %t9 = call {ptr, ptr} @note_routes__caller_s4143826191(ptr %request_s15480, ptr %response_s15481)
  store {ptr, ptr} %t9, ptr %user_s15482  ; the object IS the result
  ; [note_routes.adb:288:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %user_s15482
  %t11 = getelementptr [0 x i8], ptr @.str44, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd45, 1
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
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
  %a.bounds.25 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = icmp eq i64 %t24, %t35
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.data.38 = extractvalue {ptr, ptr} %fat, 0
  %t39 = icmp eq i64 %t24, 0
  %t40 = icmp eq i64 %t35, 0
  %t41 = and i1 %t39, %t40
  store i1 %t36, ptr %t42
  br i1 %t36, label %L950, label %L951
L950:
  %t43 = call i32 @memcmp (ptr %a.data, ptr %a.data.38, i64 %t24)
  %t44 = icmp eq i32 %t43, 0
  store i1 %t44, ptr %t42
  br label %L951
L951:
  %t45 = load i1, ptr %t42
  %t46 = or i1 %t41, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L952, label %L953  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L952:
  ; [note_routes.adb:289:10]
  ; RETURN from Remove
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L953:
  br label %L949
  ; -- END IF
L949:
  ; [note_routes.adb:291:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.51 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.51, ptr %ss.mark.50
  ; [note_routes.adb:292:10]
  ; CONST Db : ptr
  ; apply Database (function)
  %t53 = call ptr @note_routes__database_s2452536810(ptr %request_s15480)
  store ptr %t53, ptr %db_s15483
  ; [note_routes.adb:293:10]
  ; VAR Result : ptr
  %t54 = getelementptr i8, ptr %result_s15484, i64 0
  call void @llvm.memset.p0.i64(ptr %t54, i8 0, i64 27, i1 false)  ; cleared
  %t55 = getelementptr i8, ptr %result_s15484, i64 0
  %t57 = getelementptr i8, ptr %t55, i64 0  ; Succeeded default
  store i8 0, ptr %t57
  %t61 = sext i32 1 to i64
  %t62 = sext i32 5 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t69 = sext i32 1 to i64
  %t70 = sext i32 5 to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = sext i32 1 to i64
  %t76 = sext i32 5 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = sext i32 1 to i64
  %t82 = sext i32 5 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = icmp ne i64 %t80, 0
  %t88 = icmp ne i64 %t66, 0
  %t89 = or i1 %t87, %t88
  %t90 = icmp ne i64 %t74, %t86
  %t91 = and i1 %t90, %t89
  br i1 %t91, label %L954, label %L955, !prof !0
L954:
  br label %L956
L956:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t92)  ; length check failed
  unreachable
L955:
  %t95 = icmp ne i32 1, 1
  br i1 %t95, label %L957, label %L958, !prof !0
L957:
  br label %L956  ; record component array default does not slide
L958:
  %t96 = getelementptr i8, ptr %t55, i64 1  ; State default
  call void @llvm.memcpy.p0.p0.i64(ptr %t96, ptr @sparrow__postgres__no_state, i64 5, i1 false)  ; State default memcpy
  %t97 = add i32 0, 1
  %t100 = icmp sge i32 %t97, 1
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L960, label %L959, !prof !1
L959:
  br label %L956  ; bound check
L960:
  %t103 = getelementptr i8, ptr %t55, i64 6  ; First_Field default
  store i32 %t97, ptr %t103
  %t104 = add i32 0, 0
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L962, label %L961, !prof !1
L961:
  br label %L956  ; bound check
L962:
  %t110 = getelementptr i8, ptr %t55, i64 10  ; Row_Count default
  store i32 %t104, ptr %t110
  %t111 = add i32 0, 0
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L964, label %L963, !prof !1
L963:
  br label %L956  ; bound check
L964:
  %t117 = getelementptr i8, ptr %t55, i64 14  ; Column_Count default
  store i32 %t111, ptr %t117
  %t118 = add i32 0, 0
  %t121 = icmp sge i32 %t118, 0
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L966, label %L965, !prof !1
L965:
  br label %L956  ; bound check
L966:
  %t124 = getelementptr i8, ptr %t55, i64 18  ; Affected_Rows default
  store i32 %t118, ptr %t124
  %t125 = add i32 0, 0
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L968, label %L967, !prof !1
L967:
  br label %L956  ; bound check
L968:
  %t131 = getelementptr i8, ptr %t55, i64 22  ; First_Name default
  store i32 %t125, ptr %t131
  %t133 = getelementptr i8, ptr %t55, i64 26  ; As_Text default
  store i8 0, ptr %t133
  store i32 0, ptr %t136
  %t137 = call ptr @__ada_master_current()
  store ptr %t137, ptr %t138
  br label %L969
L971:
  %t139 = load ptr, ptr %t138
  call void @__ada_master_unwind(ptr %t139)
  br label %L970
L969:
  ; [note_routes.adb:295:10]
  ; CALL Query
  ; apply Query (procedure)
  %t140 = load ptr, ptr %db_s15483
  %t141 = icmp eq ptr %t140, null
  br i1 %t141, label %L973, label %L974, !prof !0
L973:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; access check (null dereference)
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L971
L974:
  %t145 = load ptr, ptr @note_routes__delete_note  ; storage of a record sized by its discriminants
  ; apply Str_UTF8 (type conversion)
  %t147 = load {ptr, ptr}, ptr %user_s15482
  %a.bounds.148 = extractvalue {ptr, ptr} %t147, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t155 = icmp sle i32 %a1.first.150, %a1.last.152
  %t156 = icmp slt i32 %a1.first.150, 1
  %t157 = icmp sgt i32 %a1.first.150, 2147483647
  %t158 = or i1 %t156, %t157  ; low bound outside index subtype
  %t159 = icmp slt i32 %a1.last.152, 1
  %t160 = icmp sgt i32 %a1.last.152, 2147483647
  %t161 = or i1 %t159, %t160  ; high bound outside index subtype
  %t162 = or i1 %t158, %t161
  %t163 = and i1 %t155, %t162  ; non-null dim bound outside index subtype
  br i1 %t163, label %L975, label %L976, !prof !0
L975:
  %t164 = ptrtoint ptr @__exc.constraint_error to i64
  %t165 = inttoptr i64 %t164 to ptr
  store ptr %t165, ptr @__current_exception  ; array bound outside target index subtype
  %t166 = load ptr, ptr @__pending_detail
  store ptr %t166, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L971
L976:
  %t167 = invoke ptr @sparrow__postgres__queries___2b_s3969984844({ptr, ptr} %t147)
          to label %L977 unwind label %L972
L977:
  store ptr %t167, ptr %t168
  store i32 1, ptr %t136
  %t169 = getelementptr i8, ptr %t146, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t169, ptr %t167, i64 42, i1 false)
  store ptr null, ptr %t168
  store i32 0, ptr %t136
  ; apply Integer_Parameter (function)
  %t171 = getelementptr [2 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd46, 1
  %t174 = add i32 0, 0
  %t175 = sext i32 %t174 to i64
  %t176 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s15480, {ptr, ptr} %fat.173, i64 %t175)
          to label %L978 unwind label %L972
L978:
  %t177 = invoke ptr @sparrow__postgres__queries___2b_s3941850523(i64 %t176)
          to label %L979 unwind label %L972
L979:
  store ptr %t177, ptr %t178
  store i32 1, ptr %t136
  %t179 = getelementptr i8, ptr %t146, i64 42
  call void @llvm.memcpy.p0.p0.i64(ptr %t179, ptr %t177, i64 42, i1 false)
  store ptr null, ptr %t178
  store i32 0, ptr %t136
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.183
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 2, ptr %a1.last.addr.184
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t146, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr %a.bounds.slot, 1
  %a.bounds.187 = extractvalue {ptr, ptr} %fat.186, 1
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
  store ptr %t146, ptr %t198
  store i64 %t197, ptr %t199
  store i32 1, ptr %t136
  invoke void @sparrow__postgres__queries__query_s4166428619(ptr %t140, ptr %t145, {ptr, ptr} %fat.186, ptr %result_s15484)
          to label %L980 unwind label %L972
L980:
  br label %L981
L972:
  %t201 = landingpad { ptr, i32 }
          cleanup
  br label %L971
L970:
  %t202 = call i64 @__ada_current_exception()
  %t203 = load ptr, ptr @__reported_detail
  %t204 = call ptr @__ada_master_current()
  store ptr %t204, ptr %t205
  br label %L982
L984:
  %t206 = load ptr, ptr %t205
  call void @__ada_master_unwind(ptr %t206)
  br label %L983
L982:
  br label %L986
L986:
  %t207 = load i32, ptr %t136
  switch i32 %t207, label %L987 [ i32 1, label %L988 ]
L988:
  store i32 0, ptr %t136
  %t208 = load ptr, ptr %t198
  %t209 = icmp ne ptr %t208, null
  br i1 %t209, label %L989, label %L986
L989:
  store ptr null, ptr %t198
  %t210 = load i64, ptr %t199
  %t214 = sub i64 %t210, 1
  %t215 = icmp eq i64 %t210, 0
  br i1 %t215, label %L993, label %L990, !prof !5  ; -> loop.exit / loop.init
L990:
  store i64 %t214, ptr %t213
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L991
L991:
  %t217 = load i64, ptr %t213
  %t218 = mul i64 %t217, 42
  %t219 = getelementptr i8, ptr %t208, i64 %t218
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t219)
          to label %L994 unwind label %L985
L994:
  br label %L992
L992:
  %t220 = icmp eq i64 %t217, 0
  br i1 %t220, label %L993, label %L995  ; -> loop.exit / loop.inc
L995:
  %t221 = sub nuw i64 %t217, 1
  store i64 %t221, ptr %t213
  br label %L991
L993:
  br label %L986
L985:
  %t222 = landingpad { ptr, i32 }
          cleanup
  br label %L984
L983:
  store i8 1, ptr @__finalize_failed
  br label %L986
L987:
  %t223 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t224 = icmp ne i8 %t223, 0
  br i1 %t224, label %L996, label %L997, !prof !0
L996:
  br label %L998
L998:
  %t225 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t225)  ; a Finalize propagated an exception
  unreachable
L997:
  store ptr %t203, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t202)  ; propagates after finalization
  unreachable
L981:
  %t226 = call ptr @__ada_master_current()
  store ptr %t226, ptr %t227
  br label %L999
L1001:
  %t228 = load ptr, ptr %t227
  call void @__ada_master_unwind(ptr %t228)
  br label %L1000
L999:
  br label %L1003
L1003:
  %t229 = load i32, ptr %t136
  switch i32 %t229, label %L1004 [ i32 1, label %L1005 ]
L1005:
  store i32 0, ptr %t136
  %t230 = load ptr, ptr %t198
  %t231 = icmp ne ptr %t230, null
  br i1 %t231, label %L1006, label %L1003
L1006:
  store ptr null, ptr %t198
  %t232 = load i64, ptr %t199
  %t236 = sub i64 %t232, 1
  %t237 = icmp eq i64 %t232, 0
  br i1 %t237, label %L1010, label %L1007, !prof !5  ; -> loop.exit / loop.init
L1007:
  store i64 %t236, ptr %t235
  %iteration.mark.238 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1008
L1008:
  %t239 = load i64, ptr %t235
  %t240 = mul i64 %t239, 42
  %t241 = getelementptr i8, ptr %t230, i64 %t240
  invoke void @sparrow__postgres__queries__parameter.finalize(ptr %t241)
          to label %L1011 unwind label %L1002
L1011:
  br label %L1009
L1009:
  %t242 = icmp eq i64 %t239, 0
  br i1 %t242, label %L1010, label %L1012  ; -> loop.exit / loop.inc
L1012:
  %t243 = sub nuw i64 %t239, 1
  store i64 %t243, ptr %t235
  br label %L1008
L1010:
  br label %L1003
L1002:
  %t244 = landingpad { ptr, i32 }
          cleanup
  br label %L1001
L1000:
  store i8 1, ptr @__finalize_failed
  br label %L1003
L1004:
  %t245 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t246 = icmp ne i8 %t245, 0
  br i1 %t246, label %L1013, label %L1014, !prof !0
L1013:
  br label %L998  ; a Finalize propagated an exception
L1014:
  ; [note_routes.adb:296:10]
  ; IF statement
  ; -- evaluate condition
  %t248 = getelementptr i8, ptr %result_s15484, i64 18  ; field
  %t249 = load i32, ptr %t248  ; .Affected_Rows
  %t250 = add i32 0, 0
  %t251 = icmp eq i32 %t249, %t250
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br i1 %t253, label %L1016, label %L1017  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1016:
  ; [note_routes.adb:297:13]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t256 = getelementptr [12 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.257 = insertvalue {ptr, ptr} undef, ptr %t256, 0
  %fat.258 = insertvalue {ptr, ptr} %fat.data.257, ptr @.bnd47, 1
  call void @note_routes__send_error_s3479104604(ptr %response_s15481, i16 404, {ptr, ptr} %fat.258)
  br label %L1015
L1017:
  ; -- ELSE branch
  ; [note_routes.adb:299:13]
  ; ASSIGN .Status :=
  %t260 = getelementptr i8, ptr %response_s15481, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 204, ptr %t260  ; assignment
  br label %L1015
  ; -- END IF
L1015:
  %ss.mark.held.262 = load { ptr, i64, i64 }, ptr %ss.mark.50
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.262)  ; secondary stack master left
  %ss.mark.held.263 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.263)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @note_routes___elab() {
entry:
  %t42 = alloca [20 x i8]  ; array aggregate (composite elems)
  %t184 = alloca i160, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t762 = alloca [94 x i8]  ; array aggregate (composite elems)
  %a.bounds.slot.786 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1019, label %L1018, !prof !1  ; stack extent probe
L1018:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1019
L1019:
  ; elaborate Issuer_Url
  %t5 = getelementptr i8, ptr @note_routes__issuer_url, i64 0
  %t6 = inttoptr i64 0 to ptr
  %t7 = getelementptr i8, ptr %t5, i64 4  ; Data default
  %t9 = icmp eq ptr %t6, null
  br i1 %t9, label %L1021, label %L1020
L1020:
  %t10 = load {ptr, ptr}, ptr %t6
  br label %L1022
L1021:
  br label %L1022
L1022:
  %t8 = phi {ptr, ptr} [ %t10, %L1020 ], [ zeroinitializer, %L1021 ]
  store {ptr, ptr} %t8, ptr %t7
  %t11 = add i32 0, 0
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L1024, label %L1023, !prof !1
L1023:
  br label %L1025
L1025:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L1024:
  %t18 = getelementptr i8, ptr %t5, i64 20  ; Last default
  store i32 %t11, ptr %t18
  ; controlled Issuer_Url
  call void @sparrow__strings__str_unbound.initialize(ptr @note_routes__issuer_url)
  ; elaborate Database_Url
  %t20 = getelementptr i8, ptr @note_routes__database_url, i64 0
  %t21 = inttoptr i64 0 to ptr
  %t22 = getelementptr i8, ptr %t20, i64 4  ; Data default
  %t24 = icmp eq ptr %t21, null
  br i1 %t24, label %L1027, label %L1026
L1026:
  %t25 = load {ptr, ptr}, ptr %t21
  br label %L1028
L1027:
  br label %L1028
L1028:
  %t23 = phi {ptr, ptr} [ %t25, %L1026 ], [ zeroinitializer, %L1027 ]
  store {ptr, ptr} %t23, ptr %t22
  %t26 = add i32 0, 0
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L1030, label %L1029, !prof !1
L1029:
  br label %L1025  ; bound check
L1030:
  %t32 = getelementptr i8, ptr %t20, i64 20  ; Last default
  store i32 %t26, ptr %t32
  ; controlled Database_Url
  call void @sparrow__strings__str_unbound.initialize(ptr @note_routes__database_url)
  ; elaborate Trusted
  call void @__ada_prot_init(ptr @note_routes__trusted, ptr null, ptr null)
  %t36 = getelementptr i8, ptr @note_routes__trusted, i64 48  ; Current default
  call void @llvm.memcpy.p0.p0.i64(ptr %t36, ptr @sparrow__jwt__key_sets__empty_set, i64 16, i1 false)  ; Current default memcpy
  %t37 = add i32 0, 0
  %t38 = getelementptr i8, ptr @note_routes__trusted, i64 64  ; When_At default
  %t39 = sext i32 %t37 to i64
  store i64 %t39, ptr %t38
  call void @note_routes__trusted.initialize(ptr @note_routes__trusted)
  store i1 true, ptr @note_routes__trusted__replace_s3431067449.elab  ; Replace body elaborated
  store i1 true, ptr @note_routes__trusted__mark_s2277500266.elab  ; Mark body elaborated
  store i1 true, ptr @note_routes__trusted__keys_s3780942240.elab  ; Keys body elaborated
  store i1 true, ptr @note_routes__trusted__fetched_s3240360202.elab  ; Fetched body elaborated
  ; elaborate Steps
  %t41 = getelementptr i8, ptr @note_routes__steps.data, i64 0
  ; apply Step (function)
  %t43 = add i32 0, 1
  %t46 = icmp sge i32 %t43, 1
  %t47 = icmp sle i32 %t43, 2147483647
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L1032, label %L1031, !prof !1
L1031:
  br label %L1025  ; bound check
L1032:
  %t49 = getelementptr [20 x i8], ptr @.str47, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t49, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd48, 1
  %t52 = getelementptr [32 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.53 = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat.54 = insertvalue {ptr, ptr} %fat.data.53, ptr @.bnd49, 1
  %t55 = getelementptr [24 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.56 = insertvalue {ptr, ptr} undef, ptr %t55, 0
  %fat.57 = insertvalue {ptr, ptr} %fat.data.56, ptr @.bnd50, 1
  %t58 = getelementptr [24 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr @.bnd51, 1
  %t61 = getelementptr [46 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.62 = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat.63 = insertvalue {ptr, ptr} %fat.data.62, ptr @.bnd52, 1
  %t64 = getelementptr [48 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr @.bnd53, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.73 = extractvalue {ptr, ptr} %fat.54, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %a.data.78 = extractvalue {ptr, ptr} %fat.54, 0
  %a.bounds.79 = extractvalue {ptr, ptr} %fat.57, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %a.data.84 = extractvalue {ptr, ptr} %fat.57, 0
  %a.bounds.85 = extractvalue {ptr, ptr} %fat.60, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %a.data.90 = extractvalue {ptr, ptr} %fat.60, 0
  %a.bounds.91 = extractvalue {ptr, ptr} %fat.63, 1
  %a1.first.addr.92 = getelementptr inbounds i32, ptr %a.bounds.91, i32 0
  %a1.first.93 = load i32, ptr %a1.first.addr.92
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.91, i32 1
  %a1.last.95 = load i32, ptr %a1.last.addr.94
  %a.data.96 = extractvalue {ptr, ptr} %fat.63, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %fat.66, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %a.data.102 = extractvalue {ptr, ptr} %fat.66, 0
  %t103 = sext i32 %a1.first to i64
  %t104 = sext i32 %a1.last to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = sext i32 %a1.first.75 to i64
  %t110 = sext i32 %a1.last.77 to i64
  %t111 = sub i64 %t110, %t109
  %t112 = add i64 %t111, 1
  %t113 = icmp sgt i64 %t109, %t110
  %t114 = select i1 %t113, i64 0, i64 %t112
  %t115 = add i64 %t108, %t114
  %t116 = sext i32 %a1.first.81 to i64
  %t117 = sext i32 %a1.last.83 to i64
  %t118 = sub i64 %t117, %t116
  %t119 = add i64 %t118, 1
  %t120 = icmp sgt i64 %t116, %t117
  %t121 = select i1 %t120, i64 0, i64 %t119
  %t122 = add i64 %t115, %t121
  %t123 = sext i32 %a1.first.87 to i64
  %t124 = sext i32 %a1.last.89 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %t129 = add i64 %t122, %t128
  %t130 = sext i32 %a1.first.93 to i64
  %t131 = sext i32 %a1.last.95 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %t136 = add i64 %t129, %t135
  %t137 = sext i32 %a1.first.99 to i64
  %t138 = sext i32 %a1.last.101 to i64
  %t139 = sub i64 %t138, %t137
  %t140 = add i64 %t139, 1
  %t141 = icmp sgt i64 %t137, %t138
  %t142 = select i1 %t141, i64 0, i64 %t140
  %t143 = add i64 %t136, %t142
  %t144 = icmp eq i64 %t108, 0
  %t145 = select i1 %t144, i32 %a1.first.75, i32 %a1.first  ; result low (null-left → right's low)
  %t146 = icmp eq i64 %t115, 0
  %t147 = select i1 %t146, i32 %a1.first.81, i32 %t145  ; result low (null-left → right's low)
  %t148 = icmp eq i64 %t122, 0
  %t149 = select i1 %t148, i32 %a1.first.87, i32 %t147  ; result low (null-left → right's low)
  %t150 = icmp eq i64 %t129, 0
  %t151 = select i1 %t150, i32 %a1.first.93, i32 %t149  ; result low (null-left → right's low)
  %t152 = icmp eq i64 %t136, 0
  %t153 = select i1 %t152, i32 %a1.first.99, i32 %t151  ; result low (null-left → right's low)
  %t154 = sext i32 %t153 to i64
  %t155 = add i64 %t154, %t143
  %t156 = sub i64 %t155, 1  ; low + total_len - 1
  %t157 = sext i32 %a1.last.101 to i64
  %t158 = select i1 %t152, i64 %t157, i64 %t156  ; result high (null-left → right's high)
  %t159 = icmp ne i64 %t143, 0
  %t161 = sext i32 2147483647 to i64
  %t162 = icmp sgt i64 %t158, %t161
  %t163 = and i1 %t162, %t159  ; upper-bound check (non-null result)
  br i1 %t163, label %L1033, label %L1034, !prof !0
L1033:
  br label %L1025  ; catenation result upper bound exceeds index subtype
L1034:
  %a.block.bytes = add i64 %t143, 8  ; bounds and elements together
  %a.bounds.165 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.166 = getelementptr i8, ptr %a.bounds.165, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.166, ptr %a.data, i64 %t108, i1 false)
  %t167 = getelementptr i8, ptr %a.data.166, i64 %t108
  call void @llvm.memcpy.p0.p0.i64(ptr %t167, ptr %a.data.78, i64 %t114, i1 false)
  %t168 = add i64 %t108, %t114  ; past operand 2
  %t169 = getelementptr i8, ptr %a.data.166, i64 %t168
  call void @llvm.memcpy.p0.p0.i64(ptr %t169, ptr %a.data.84, i64 %t121, i1 false)
  %t170 = add i64 %t168, %t121  ; past operand 3
  %t171 = getelementptr i8, ptr %a.data.166, i64 %t170
  call void @llvm.memcpy.p0.p0.i64(ptr %t171, ptr %a.data.90, i64 %t128, i1 false)
  %t172 = add i64 %t170, %t128  ; past operand 4
  %t173 = getelementptr i8, ptr %a.data.166, i64 %t172
  call void @llvm.memcpy.p0.p0.i64(ptr %t173, ptr %a.data.96, i64 %t135, i1 false)
  %t174 = add i64 %t172, %t135  ; past operand 5
  %t175 = getelementptr i8, ptr %a.data.166, i64 %t174
  call void @llvm.memcpy.p0.p0.i64(ptr %t175, ptr %a.data.102, i64 %t142, i1 false)
  %t176 = trunc i64 %t158 to i32
  %a1.first.addr.177 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  store i32 %t153, ptr %a1.first.addr.177
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  store i32 %t176, ptr %a1.last.addr.178
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %a.data.166, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr %a.bounds.165, 1
  %t181 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t181, label %L1036, label %L1035, !prof !1
L1035:
  br label %L1037
L1037:
  %t182 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t182)  ; subprogram body not yet elaborated
  unreachable
L1036:
  %t183 = call i160 @sparrow__migrations__step_s3322750333(i32 %t43, {ptr, ptr} %fat.180)
  store i160 %t183, ptr %t184, align 8
  %t185 = getelementptr i8, ptr %t42, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t185, ptr %t184, i64 20, i1 false)
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.189
  %a1.last.addr.190 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.190
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %t42, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr %a.bounds.slot, 1
  %a.data.193 = extractvalue {ptr, ptr} %fat.192, 0
  %a.bounds.194 = extractvalue {ptr, ptr} %fat.192, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %t199 = sext i32 %a1.first.196 to i64
  %t200 = sext i32 %a1.last.198 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = icmp slt i64 %t204, 0
  %t206 = select i1 %t205, i64 0, i64 %t204
  %t207 = mul i64 %t206, 20  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t41, ptr %a.data.193, i64 %t207, i1 false)
  ; elaborate List_Notes
  ; apply Define (function)
  %t208 = getelementptr [10 x i8], ptr @.str53, i64 0, i64 0
  %fat.data.209 = insertvalue {ptr, ptr} undef, ptr %t208, 0
  %fat.210 = insertvalue {ptr, ptr} %fat.data.209, ptr @.bnd54, 1
  %t211 = getelementptr [7 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.212 = insertvalue {ptr, ptr} undef, ptr %t211, 0
  %fat.213 = insertvalue {ptr, ptr} %fat.data.212, ptr @.bnd55, 1
  %t214 = load {ptr, ptr}, ptr @note_routes__columns
  %t215 = getelementptr [55 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.216 = insertvalue {ptr, ptr} undef, ptr %t215, 0
  %fat.217 = insertvalue {ptr, ptr} %fat.data.216, ptr @.bnd56, 1
  %a.bounds.218 = extractvalue {ptr, ptr} %fat.213, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %a.data.223 = extractvalue {ptr, ptr} %fat.213, 0
  %a.bounds.224 = extractvalue {ptr, ptr} %t214, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %a.data.229 = extractvalue {ptr, ptr} %t214, 0
  %a.bounds.230 = extractvalue {ptr, ptr} %fat.217, 1
  %a1.first.addr.231 = getelementptr inbounds i32, ptr %a.bounds.230, i32 0
  %a1.first.232 = load i32, ptr %a1.first.addr.231
  %a1.last.addr.233 = getelementptr inbounds i32, ptr %a.bounds.230, i32 1
  %a1.last.234 = load i32, ptr %a1.last.addr.233
  %a.data.235 = extractvalue {ptr, ptr} %fat.217, 0
  %t236 = sext i32 %a1.first.220 to i64
  %t237 = sext i32 %a1.last.222 to i64
  %t238 = sub i64 %t237, %t236
  %t239 = add i64 %t238, 1
  %t240 = icmp sgt i64 %t236, %t237
  %t241 = select i1 %t240, i64 0, i64 %t239
  %t242 = sext i32 %a1.first.226 to i64
  %t243 = sext i32 %a1.last.228 to i64
  %t244 = sub i64 %t243, %t242
  %t245 = add i64 %t244, 1
  %t246 = icmp sgt i64 %t242, %t243
  %t247 = select i1 %t246, i64 0, i64 %t245
  %t248 = add i64 %t241, %t247
  %t249 = sext i32 %a1.first.232 to i64
  %t250 = sext i32 %a1.last.234 to i64
  %t251 = sub i64 %t250, %t249
  %t252 = add i64 %t251, 1
  %t253 = icmp sgt i64 %t249, %t250
  %t254 = select i1 %t253, i64 0, i64 %t252
  %t255 = add i64 %t248, %t254
  %t256 = icmp eq i64 %t241, 0
  %t257 = select i1 %t256, i32 %a1.first.226, i32 %a1.first.220  ; result low (null-left → right's low)
  %t258 = icmp eq i64 %t248, 0
  %t259 = select i1 %t258, i32 %a1.first.232, i32 %t257  ; result low (null-left → right's low)
  %t260 = sext i32 %t259 to i64
  %t261 = add i64 %t260, %t255
  %t262 = sub i64 %t261, 1  ; low + total_len - 1
  %t263 = sext i32 %a1.last.234 to i64
  %t264 = select i1 %t258, i64 %t263, i64 %t262  ; result high (null-left → right's high)
  %t265 = icmp ne i64 %t255, 0
  %t267 = sext i32 2147483647 to i64
  %t268 = icmp sgt i64 %t264, %t267
  %t269 = and i1 %t268, %t265  ; upper-bound check (non-null result)
  br i1 %t269, label %L1038, label %L1039, !prof !0
L1038:
  br label %L1025  ; catenation result upper bound exceeds index subtype
L1039:
  %a.block.bytes.270 = add i64 %t255, 8  ; bounds and elements together
  %a.bounds.271 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.270)
  %a.data.272 = getelementptr i8, ptr %a.bounds.271, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.272, ptr %a.data.223, i64 %t241, i1 false)
  %t273 = getelementptr i8, ptr %a.data.272, i64 %t241
  call void @llvm.memcpy.p0.p0.i64(ptr %t273, ptr %a.data.229, i64 %t247, i1 false)
  %t274 = add i64 %t241, %t247  ; past operand 2
  %t275 = getelementptr i8, ptr %a.data.272, i64 %t274
  call void @llvm.memcpy.p0.p0.i64(ptr %t275, ptr %a.data.235, i64 %t254, i1 false)
  %t276 = trunc i64 %t264 to i32
  %a1.first.addr.277 = getelementptr inbounds i32, ptr %a.bounds.271, i32 0
  store i32 %t259, ptr %a1.first.addr.277
  %a1.last.addr.278 = getelementptr inbounds i32, ptr %a.bounds.271, i32 1
  store i32 %t276, ptr %a1.last.addr.278
  %fat.data.279 = insertvalue {ptr, ptr} undef, ptr %a.data.272, 0
  %fat.280 = insertvalue {ptr, ptr} %fat.data.279, ptr %a.bounds.271, 1
  %t281 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t281, label %L1041, label %L1040, !prof !1
L1040:
  br label %L1037  ; subprogram body not yet elaborated
L1041:
  %fat.data.283 = insertvalue {ptr, ptr} undef, ptr @sparrow__postgres__no_parameters, 0
  %fat.284 = insertvalue {ptr, ptr} %fat.data.283, ptr @.bnd57, 1
  %t285 = call ptr @sparrow__postgres__define_s3540504727({ptr, ptr} %fat.210, {ptr, ptr} %fat.280, {ptr, ptr} %fat.284)
  %t286 = getelementptr i8, ptr %t285, i64 0
  %t287 = load i32, ptr %t286  ; instance discriminant
  %t288 = sext i32 %t287 to i64
  %t289 = getelementptr i8, ptr %t285, i64 4
  %t290 = load i32, ptr %t289  ; instance discriminant
  %t291 = sext i32 %t290 to i64
  %t292 = getelementptr i8, ptr %t285, i64 8
  %t293 = load i32, ptr %t292  ; instance discriminant
  %t294 = sext i32 %t293 to i64
  %t297 = add i64 0, 4
  %t299 = add i64 %t297, 4
  %t301 = add i64 %t299, 4
  %t304 = sext i64 1 to i128
  %t305 = sext i64 %t288 to i128
  %t306 = sub i128 %t305, %t304
  %t307 = add i128 %t306, 1
  %t308 = icmp sgt i128 %t304, %t305
  %t309 = select i1 %t308, i128 0, i128 %t307
  %t310 = trunc i128 %t309 to i64
  %t311 = mul i64 1, %t310
  %t312 = add i64 %t301, %t311
  %t315 = sext i64 1 to i128
  %t316 = sext i64 %t291 to i128
  %t317 = sub i128 %t316, %t315
  %t318 = add i128 %t317, 1
  %t319 = icmp sgt i128 %t315, %t316
  %t320 = select i1 %t319, i128 0, i128 %t318
  %t321 = trunc i128 %t320 to i64
  %t322 = mul i64 1, %t321
  %t323 = add i64 %t312, %t322
  %t325 = add i64 %t323, 262140
  %t326 = call ptr @__ada_allocate (i64 %t325)
  call void @llvm.memset.p0.i64(ptr %t326, i8 0, i64 %t325, i1 false)  ; cleared before initialisation
  store ptr %t326, ptr @note_routes__list_notes  ; record sized by its initial value
  %t327 = getelementptr i8, ptr %t285, i64 0
  %t328 = load i32, ptr %t327  ; instance discriminant
  %t329 = sext i32 %t328 to i64
  %t330 = getelementptr i8, ptr %t285, i64 4
  %t331 = load i32, ptr %t330  ; instance discriminant
  %t332 = sext i32 %t331 to i64
  %t333 = getelementptr i8, ptr %t285, i64 8
  %t334 = load i32, ptr %t333  ; instance discriminant
  %t335 = sext i32 %t334 to i64
  %t338 = add i64 0, 4
  %t340 = add i64 %t338, 4
  %t342 = add i64 %t340, 4
  %t345 = sext i64 1 to i128
  %t346 = sext i64 %t329 to i128
  %t347 = sub i128 %t346, %t345
  %t348 = add i128 %t347, 1
  %t349 = icmp sgt i128 %t345, %t346
  %t350 = select i1 %t349, i128 0, i128 %t348
  %t351 = trunc i128 %t350 to i64
  %t352 = mul i64 1, %t351
  %t353 = add i64 %t342, %t352
  %t356 = sext i64 1 to i128
  %t357 = sext i64 %t332 to i128
  %t358 = sub i128 %t357, %t356
  %t359 = add i128 %t358, 1
  %t360 = icmp sgt i128 %t356, %t357
  %t361 = select i1 %t360, i128 0, i128 %t359
  %t362 = trunc i128 %t361 to i64
  %t363 = mul i64 1, %t362
  %t364 = add i64 %t353, %t363
  %t366 = add i64 %t364, 262140
  %t367 = load ptr, ptr @note_routes__list_notes  ; storage of a record sized by its discriminants
  call void @llvm.memcpy.p0.p0.i64(ptr %t367, ptr %t285, i64 %t366, i1 false)  ; record sized by its initial value
  ; elaborate Find_Note
  ; apply Define (function)
  %t368 = getelementptr [9 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.369 = insertvalue {ptr, ptr} undef, ptr %t368, 0
  %fat.370 = insertvalue {ptr, ptr} %fat.data.369, ptr @.bnd58, 1
  %t371 = getelementptr [7 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.372 = insertvalue {ptr, ptr} undef, ptr %t371, 0
  %fat.373 = insertvalue {ptr, ptr} %fat.data.372, ptr @.bnd59, 1
  %t374 = load {ptr, ptr}, ptr @note_routes__columns
  %t375 = getelementptr [40 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.376 = insertvalue {ptr, ptr} undef, ptr %t375, 0
  %fat.377 = insertvalue {ptr, ptr} %fat.data.376, ptr @.bnd60, 1
  %a.bounds.378 = extractvalue {ptr, ptr} %fat.373, 1
  %a1.first.addr.379 = getelementptr inbounds i32, ptr %a.bounds.378, i32 0
  %a1.first.380 = load i32, ptr %a1.first.addr.379
  %a1.last.addr.381 = getelementptr inbounds i32, ptr %a.bounds.378, i32 1
  %a1.last.382 = load i32, ptr %a1.last.addr.381
  %a.data.383 = extractvalue {ptr, ptr} %fat.373, 0
  %a.bounds.384 = extractvalue {ptr, ptr} %t374, 1
  %a1.first.addr.385 = getelementptr inbounds i32, ptr %a.bounds.384, i32 0
  %a1.first.386 = load i32, ptr %a1.first.addr.385
  %a1.last.addr.387 = getelementptr inbounds i32, ptr %a.bounds.384, i32 1
  %a1.last.388 = load i32, ptr %a1.last.addr.387
  %a.data.389 = extractvalue {ptr, ptr} %t374, 0
  %a.bounds.390 = extractvalue {ptr, ptr} %fat.377, 1
  %a1.first.addr.391 = getelementptr inbounds i32, ptr %a.bounds.390, i32 0
  %a1.first.392 = load i32, ptr %a1.first.addr.391
  %a1.last.addr.393 = getelementptr inbounds i32, ptr %a.bounds.390, i32 1
  %a1.last.394 = load i32, ptr %a1.last.addr.393
  %a.data.395 = extractvalue {ptr, ptr} %fat.377, 0
  %t396 = sext i32 %a1.first.380 to i64
  %t397 = sext i32 %a1.last.382 to i64
  %t398 = sub i64 %t397, %t396
  %t399 = add i64 %t398, 1
  %t400 = icmp sgt i64 %t396, %t397
  %t401 = select i1 %t400, i64 0, i64 %t399
  %t402 = sext i32 %a1.first.386 to i64
  %t403 = sext i32 %a1.last.388 to i64
  %t404 = sub i64 %t403, %t402
  %t405 = add i64 %t404, 1
  %t406 = icmp sgt i64 %t402, %t403
  %t407 = select i1 %t406, i64 0, i64 %t405
  %t408 = add i64 %t401, %t407
  %t409 = sext i32 %a1.first.392 to i64
  %t410 = sext i32 %a1.last.394 to i64
  %t411 = sub i64 %t410, %t409
  %t412 = add i64 %t411, 1
  %t413 = icmp sgt i64 %t409, %t410
  %t414 = select i1 %t413, i64 0, i64 %t412
  %t415 = add i64 %t408, %t414
  %t416 = icmp eq i64 %t401, 0
  %t417 = select i1 %t416, i32 %a1.first.386, i32 %a1.first.380  ; result low (null-left → right's low)
  %t418 = icmp eq i64 %t408, 0
  %t419 = select i1 %t418, i32 %a1.first.392, i32 %t417  ; result low (null-left → right's low)
  %t420 = sext i32 %t419 to i64
  %t421 = add i64 %t420, %t415
  %t422 = sub i64 %t421, 1  ; low + total_len - 1
  %t423 = sext i32 %a1.last.394 to i64
  %t424 = select i1 %t418, i64 %t423, i64 %t422  ; result high (null-left → right's high)
  %t425 = icmp ne i64 %t415, 0
  %t427 = sext i32 2147483647 to i64
  %t428 = icmp sgt i64 %t424, %t427
  %t429 = and i1 %t428, %t425  ; upper-bound check (non-null result)
  br i1 %t429, label %L1042, label %L1043, !prof !0
L1042:
  br label %L1025  ; catenation result upper bound exceeds index subtype
L1043:
  %a.block.bytes.430 = add i64 %t415, 8  ; bounds and elements together
  %a.bounds.431 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.430)
  %a.data.432 = getelementptr i8, ptr %a.bounds.431, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.432, ptr %a.data.383, i64 %t401, i1 false)
  %t433 = getelementptr i8, ptr %a.data.432, i64 %t401
  call void @llvm.memcpy.p0.p0.i64(ptr %t433, ptr %a.data.389, i64 %t407, i1 false)
  %t434 = add i64 %t401, %t407  ; past operand 2
  %t435 = getelementptr i8, ptr %a.data.432, i64 %t434
  call void @llvm.memcpy.p0.p0.i64(ptr %t435, ptr %a.data.395, i64 %t414, i1 false)
  %t436 = trunc i64 %t424 to i32
  %a1.first.addr.437 = getelementptr inbounds i32, ptr %a.bounds.431, i32 0
  store i32 %t419, ptr %a1.first.addr.437
  %a1.last.addr.438 = getelementptr inbounds i32, ptr %a.bounds.431, i32 1
  store i32 %t436, ptr %a1.last.addr.438
  %fat.data.439 = insertvalue {ptr, ptr} undef, ptr %a.data.432, 0
  %fat.440 = insertvalue {ptr, ptr} %fat.data.439, ptr %a.bounds.431, 1
  %t441 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t441, label %L1045, label %L1044, !prof !1
L1044:
  br label %L1037  ; subprogram body not yet elaborated
L1045:
  %fat.data.443 = insertvalue {ptr, ptr} undef, ptr @sparrow__postgres__no_parameters, 0
  %fat.444 = insertvalue {ptr, ptr} %fat.data.443, ptr @.bnd61, 1
  %t445 = call ptr @sparrow__postgres__define_s3540504727({ptr, ptr} %fat.370, {ptr, ptr} %fat.440, {ptr, ptr} %fat.444)
  %t446 = getelementptr i8, ptr %t445, i64 0
  %t447 = load i32, ptr %t446  ; instance discriminant
  %t448 = sext i32 %t447 to i64
  %t449 = getelementptr i8, ptr %t445, i64 4
  %t450 = load i32, ptr %t449  ; instance discriminant
  %t451 = sext i32 %t450 to i64
  %t452 = getelementptr i8, ptr %t445, i64 8
  %t453 = load i32, ptr %t452  ; instance discriminant
  %t454 = sext i32 %t453 to i64
  %t457 = add i64 0, 4
  %t459 = add i64 %t457, 4
  %t461 = add i64 %t459, 4
  %t464 = sext i64 1 to i128
  %t465 = sext i64 %t448 to i128
  %t466 = sub i128 %t465, %t464
  %t467 = add i128 %t466, 1
  %t468 = icmp sgt i128 %t464, %t465
  %t469 = select i1 %t468, i128 0, i128 %t467
  %t470 = trunc i128 %t469 to i64
  %t471 = mul i64 1, %t470
  %t472 = add i64 %t461, %t471
  %t475 = sext i64 1 to i128
  %t476 = sext i64 %t451 to i128
  %t477 = sub i128 %t476, %t475
  %t478 = add i128 %t477, 1
  %t479 = icmp sgt i128 %t475, %t476
  %t480 = select i1 %t479, i128 0, i128 %t478
  %t481 = trunc i128 %t480 to i64
  %t482 = mul i64 1, %t481
  %t483 = add i64 %t472, %t482
  %t485 = add i64 %t483, 262140
  %t486 = call ptr @__ada_allocate (i64 %t485)
  call void @llvm.memset.p0.i64(ptr %t486, i8 0, i64 %t485, i1 false)  ; cleared before initialisation
  store ptr %t486, ptr @note_routes__find_note  ; record sized by its initial value
  %t487 = getelementptr i8, ptr %t445, i64 0
  %t488 = load i32, ptr %t487  ; instance discriminant
  %t489 = sext i32 %t488 to i64
  %t490 = getelementptr i8, ptr %t445, i64 4
  %t491 = load i32, ptr %t490  ; instance discriminant
  %t492 = sext i32 %t491 to i64
  %t493 = getelementptr i8, ptr %t445, i64 8
  %t494 = load i32, ptr %t493  ; instance discriminant
  %t495 = sext i32 %t494 to i64
  %t498 = add i64 0, 4
  %t500 = add i64 %t498, 4
  %t502 = add i64 %t500, 4
  %t505 = sext i64 1 to i128
  %t506 = sext i64 %t489 to i128
  %t507 = sub i128 %t506, %t505
  %t508 = add i128 %t507, 1
  %t509 = icmp sgt i128 %t505, %t506
  %t510 = select i1 %t509, i128 0, i128 %t508
  %t511 = trunc i128 %t510 to i64
  %t512 = mul i64 1, %t511
  %t513 = add i64 %t502, %t512
  %t516 = sext i64 1 to i128
  %t517 = sext i64 %t492 to i128
  %t518 = sub i128 %t517, %t516
  %t519 = add i128 %t518, 1
  %t520 = icmp sgt i128 %t516, %t517
  %t521 = select i1 %t520, i128 0, i128 %t519
  %t522 = trunc i128 %t521 to i64
  %t523 = mul i64 1, %t522
  %t524 = add i64 %t513, %t523
  %t526 = add i64 %t524, 262140
  %t527 = load ptr, ptr @note_routes__find_note  ; storage of a record sized by its discriminants
  call void @llvm.memcpy.p0.p0.i64(ptr %t527, ptr %t445, i64 %t526, i1 false)  ; record sized by its initial value
  ; elaborate Add_Note
  ; apply Define (function)
  %t528 = getelementptr [8 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.529 = insertvalue {ptr, ptr} undef, ptr %t528, 0
  %fat.530 = insertvalue {ptr, ptr} %fat.data.529, ptr @.bnd62, 1
  %t531 = getelementptr [58 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.532 = insertvalue {ptr, ptr} undef, ptr %t531, 0
  %fat.533 = insertvalue {ptr, ptr} %fat.data.532, ptr @.bnd63, 1
  %t534 = load {ptr, ptr}, ptr @note_routes__columns
  %a.bounds.535 = extractvalue {ptr, ptr} %fat.533, 1
  %a1.first.addr.536 = getelementptr inbounds i32, ptr %a.bounds.535, i32 0
  %a1.first.537 = load i32, ptr %a1.first.addr.536
  %a1.last.addr.538 = getelementptr inbounds i32, ptr %a.bounds.535, i32 1
  %a1.last.539 = load i32, ptr %a1.last.addr.538
  %a.data.540 = extractvalue {ptr, ptr} %fat.533, 0
  %a.bounds.541 = extractvalue {ptr, ptr} %t534, 1
  %a1.first.addr.542 = getelementptr inbounds i32, ptr %a.bounds.541, i32 0
  %a1.first.543 = load i32, ptr %a1.first.addr.542
  %a1.last.addr.544 = getelementptr inbounds i32, ptr %a.bounds.541, i32 1
  %a1.last.545 = load i32, ptr %a1.last.addr.544
  %a.data.546 = extractvalue {ptr, ptr} %t534, 0
  %t547 = sext i32 %a1.first.537 to i64
  %t548 = sext i32 %a1.last.539 to i64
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
  %t561 = select i1 %t560, i32 %a1.first.543, i32 %a1.first.537  ; result low (null-left → right's low)
  %t562 = sext i32 %t561 to i64
  %t563 = add i64 %t562, %t559
  %t564 = sub i64 %t563, 1  ; low + total_len - 1
  %t565 = sext i32 %a1.last.545 to i64
  %t566 = select i1 %t560, i64 %t565, i64 %t564  ; result high (null-left → right's high)
  %t567 = icmp ne i64 %t559, 0
  %t569 = sext i32 2147483647 to i64
  %t570 = icmp sgt i64 %t566, %t569
  %t571 = and i1 %t570, %t567  ; upper-bound check (non-null result)
  br i1 %t571, label %L1046, label %L1047, !prof !0
L1046:
  br label %L1025  ; catenation result upper bound exceeds index subtype
L1047:
  %a.block.bytes.572 = add i64 %t559, 8  ; bounds and elements together
  %a.bounds.573 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.572)
  %a.data.574 = getelementptr i8, ptr %a.bounds.573, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.574, ptr %a.data.540, i64 %t552, i1 false)
  %t575 = getelementptr i8, ptr %a.data.574, i64 %t552
  call void @llvm.memcpy.p0.p0.i64(ptr %t575, ptr %a.data.546, i64 %t558, i1 false)
  %t576 = trunc i64 %t566 to i32
  %a1.first.addr.577 = getelementptr inbounds i32, ptr %a.bounds.573, i32 0
  store i32 %t561, ptr %a1.first.addr.577
  %a1.last.addr.578 = getelementptr inbounds i32, ptr %a.bounds.573, i32 1
  store i32 %t576, ptr %a1.last.addr.578
  %fat.data.579 = insertvalue {ptr, ptr} undef, ptr %a.data.574, 0
  %fat.580 = insertvalue {ptr, ptr} %fat.data.579, ptr %a.bounds.573, 1
  %t581 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t581, label %L1049, label %L1048, !prof !1
L1048:
  br label %L1037  ; subprogram body not yet elaborated
L1049:
  %fat.data.583 = insertvalue {ptr, ptr} undef, ptr @sparrow__postgres__no_parameters, 0
  %fat.584 = insertvalue {ptr, ptr} %fat.data.583, ptr @.bnd64, 1
  %t585 = call ptr @sparrow__postgres__define_s3540504727({ptr, ptr} %fat.530, {ptr, ptr} %fat.580, {ptr, ptr} %fat.584)
  %t586 = getelementptr i8, ptr %t585, i64 0
  %t587 = load i32, ptr %t586  ; instance discriminant
  %t588 = sext i32 %t587 to i64
  %t589 = getelementptr i8, ptr %t585, i64 4
  %t590 = load i32, ptr %t589  ; instance discriminant
  %t591 = sext i32 %t590 to i64
  %t592 = getelementptr i8, ptr %t585, i64 8
  %t593 = load i32, ptr %t592  ; instance discriminant
  %t594 = sext i32 %t593 to i64
  %t597 = add i64 0, 4
  %t599 = add i64 %t597, 4
  %t601 = add i64 %t599, 4
  %t604 = sext i64 1 to i128
  %t605 = sext i64 %t588 to i128
  %t606 = sub i128 %t605, %t604
  %t607 = add i128 %t606, 1
  %t608 = icmp sgt i128 %t604, %t605
  %t609 = select i1 %t608, i128 0, i128 %t607
  %t610 = trunc i128 %t609 to i64
  %t611 = mul i64 1, %t610
  %t612 = add i64 %t601, %t611
  %t615 = sext i64 1 to i128
  %t616 = sext i64 %t591 to i128
  %t617 = sub i128 %t616, %t615
  %t618 = add i128 %t617, 1
  %t619 = icmp sgt i128 %t615, %t616
  %t620 = select i1 %t619, i128 0, i128 %t618
  %t621 = trunc i128 %t620 to i64
  %t622 = mul i64 1, %t621
  %t623 = add i64 %t612, %t622
  %t625 = add i64 %t623, 262140
  %t626 = call ptr @__ada_allocate (i64 %t625)
  call void @llvm.memset.p0.i64(ptr %t626, i8 0, i64 %t625, i1 false)  ; cleared before initialisation
  store ptr %t626, ptr @note_routes__add_note  ; record sized by its initial value
  %t627 = getelementptr i8, ptr %t585, i64 0
  %t628 = load i32, ptr %t627  ; instance discriminant
  %t629 = sext i32 %t628 to i64
  %t630 = getelementptr i8, ptr %t585, i64 4
  %t631 = load i32, ptr %t630  ; instance discriminant
  %t632 = sext i32 %t631 to i64
  %t633 = getelementptr i8, ptr %t585, i64 8
  %t634 = load i32, ptr %t633  ; instance discriminant
  %t635 = sext i32 %t634 to i64
  %t638 = add i64 0, 4
  %t640 = add i64 %t638, 4
  %t642 = add i64 %t640, 4
  %t645 = sext i64 1 to i128
  %t646 = sext i64 %t629 to i128
  %t647 = sub i128 %t646, %t645
  %t648 = add i128 %t647, 1
  %t649 = icmp sgt i128 %t645, %t646
  %t650 = select i1 %t649, i128 0, i128 %t648
  %t651 = trunc i128 %t650 to i64
  %t652 = mul i64 1, %t651
  %t653 = add i64 %t642, %t652
  %t656 = sext i64 1 to i128
  %t657 = sext i64 %t632 to i128
  %t658 = sub i128 %t657, %t656
  %t659 = add i128 %t658, 1
  %t660 = icmp sgt i128 %t656, %t657
  %t661 = select i1 %t660, i128 0, i128 %t659
  %t662 = trunc i128 %t661 to i64
  %t663 = mul i64 1, %t662
  %t664 = add i64 %t653, %t663
  %t666 = add i64 %t664, 262140
  %t667 = load ptr, ptr @note_routes__add_note  ; storage of a record sized by its discriminants
  call void @llvm.memcpy.p0.p0.i64(ptr %t667, ptr %t585, i64 %t666, i1 false)  ; record sized by its initial value
  ; elaborate Delete_Note
  ; apply Define (function)
  %t668 = getelementptr [11 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.669 = insertvalue {ptr, ptr} undef, ptr %t668, 0
  %fat.670 = insertvalue {ptr, ptr} %fat.data.669, ptr @.bnd65, 1
  %t671 = getelementptr [46 x i8], ptr @.str62, i64 0, i64 0
  %fat.data.672 = insertvalue {ptr, ptr} undef, ptr %t671, 0
  %fat.673 = insertvalue {ptr, ptr} %fat.data.672, ptr @.bnd66, 1
  %t674 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t674, label %L1051, label %L1050, !prof !1
L1050:
  br label %L1037  ; subprogram body not yet elaborated
L1051:
  %fat.data.676 = insertvalue {ptr, ptr} undef, ptr @sparrow__postgres__no_parameters, 0
  %fat.677 = insertvalue {ptr, ptr} %fat.data.676, ptr @.bnd67, 1
  %t678 = call ptr @sparrow__postgres__define_s3540504727({ptr, ptr} %fat.670, {ptr, ptr} %fat.673, {ptr, ptr} %fat.677)
  %t679 = getelementptr i8, ptr %t678, i64 0
  %t680 = load i32, ptr %t679  ; instance discriminant
  %t681 = sext i32 %t680 to i64
  %t682 = getelementptr i8, ptr %t678, i64 4
  %t683 = load i32, ptr %t682  ; instance discriminant
  %t684 = sext i32 %t683 to i64
  %t685 = getelementptr i8, ptr %t678, i64 8
  %t686 = load i32, ptr %t685  ; instance discriminant
  %t687 = sext i32 %t686 to i64
  %t690 = add i64 0, 4
  %t692 = add i64 %t690, 4
  %t694 = add i64 %t692, 4
  %t697 = sext i64 1 to i128
  %t698 = sext i64 %t681 to i128
  %t699 = sub i128 %t698, %t697
  %t700 = add i128 %t699, 1
  %t701 = icmp sgt i128 %t697, %t698
  %t702 = select i1 %t701, i128 0, i128 %t700
  %t703 = trunc i128 %t702 to i64
  %t704 = mul i64 1, %t703
  %t705 = add i64 %t694, %t704
  %t708 = sext i64 1 to i128
  %t709 = sext i64 %t684 to i128
  %t710 = sub i128 %t709, %t708
  %t711 = add i128 %t710, 1
  %t712 = icmp sgt i128 %t708, %t709
  %t713 = select i1 %t712, i128 0, i128 %t711
  %t714 = trunc i128 %t713 to i64
  %t715 = mul i64 1, %t714
  %t716 = add i64 %t705, %t715
  %t718 = add i64 %t716, 262140
  %t719 = call ptr @__ada_allocate (i64 %t718)
  call void @llvm.memset.p0.i64(ptr %t719, i8 0, i64 %t718, i1 false)  ; cleared before initialisation
  store ptr %t719, ptr @note_routes__delete_note  ; record sized by its initial value
  %t720 = getelementptr i8, ptr %t678, i64 0
  %t721 = load i32, ptr %t720  ; instance discriminant
  %t722 = sext i32 %t721 to i64
  %t723 = getelementptr i8, ptr %t678, i64 4
  %t724 = load i32, ptr %t723  ; instance discriminant
  %t725 = sext i32 %t724 to i64
  %t726 = getelementptr i8, ptr %t678, i64 8
  %t727 = load i32, ptr %t726  ; instance discriminant
  %t728 = sext i32 %t727 to i64
  %t731 = add i64 0, 4
  %t733 = add i64 %t731, 4
  %t735 = add i64 %t733, 4
  %t738 = sext i64 1 to i128
  %t739 = sext i64 %t722 to i128
  %t740 = sub i128 %t739, %t738
  %t741 = add i128 %t740, 1
  %t742 = icmp sgt i128 %t738, %t739
  %t743 = select i1 %t742, i128 0, i128 %t741
  %t744 = trunc i128 %t743 to i64
  %t745 = mul i64 1, %t744
  %t746 = add i64 %t735, %t745
  %t749 = sext i64 1 to i128
  %t750 = sext i64 %t725 to i128
  %t751 = sub i128 %t750, %t749
  %t752 = add i128 %t751, 1
  %t753 = icmp sgt i128 %t749, %t750
  %t754 = select i1 %t753, i128 0, i128 %t752
  %t755 = trunc i128 %t754 to i64
  %t756 = mul i64 1, %t755
  %t757 = add i64 %t746, %t756
  %t759 = add i64 %t757, 262140
  %t760 = load ptr, ptr @note_routes__delete_note  ; storage of a record sized by its discriminants
  call void @llvm.memcpy.p0.p0.i64(ptr %t760, ptr %t678, i64 %t759, i1 false)  ; record sized by its initial value
  store i1 true, ptr @note_routes__open_connection_s2335419486.elab  ; Open_Connection body elaborated
  store i1 true, ptr @note_routes__close_connection_s2335419486.elab  ; Close_Connection body elaborated
  store i1 true, ptr @note_routes__database_ready_s3092824268.elab  ; Database_Ready body elaborated
  store i1 true, ptr @note_routes__start_s4156967407.elab  ; Start body elaborated
  store i1 true, ptr @note_routes__list_s2983952399.elab  ; List body elaborated
  ; elaborate Note_Rules
  %t761 = getelementptr i8, ptr @note_routes__note_rules.data, i64 0
  ; apply Required (function)
  %t763 = getelementptr [4 x i8], ptr @.str63, i64 0, i64 0
  %fat.data.764 = insertvalue {ptr, ptr} undef, ptr %t763, 0
  %fat.765 = insertvalue {ptr, ptr} %fat.data.764, ptr @.bnd68, 1
  %t767 = add i32 0, 1
  %t770 = icmp sge i32 %t767, 0
  %t771 = icmp sle i32 %t767, 2147483647
  %t772 = and i1 %t770, %t771
  br i1 %t772, label %L1053, label %L1052, !prof !1
L1052:
  br label %L1025  ; bound check
L1053:
  %t773 = add i32 0, 10000
  %t776 = icmp sge i32 %t773, 0
  %t777 = icmp sle i32 %t773, 2147483647
  %t778 = and i1 %t776, %t777
  br i1 %t778, label %L1055, label %L1054, !prof !1
L1054:
  br label %L1025  ; bound check
L1055:
  %t779 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t779, label %L1057, label %L1056, !prof !1
L1056:
  br label %L1037  ; subprogram body not yet elaborated
L1057:
  %t780 = add i64 0, -9223372036854775808  ; First'FIRST
  %t781 = add i64 0, 9223372036854775807  ; Last'LAST
  %t782 = call ptr @sparrow__json__required_s2395580118({ptr, ptr} %fat.765, i8 0, i32 %t767, i32 %t773, i64 %t780, i64 %t781)
  %t783 = getelementptr i8, ptr %t762, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t783, ptr %t782, i64 94, i1 false)
  %a1.first.addr.787 = getelementptr inbounds i32, ptr %a.bounds.slot.786, i32 0
  store i32 1, ptr %a1.first.addr.787
  %a1.last.addr.788 = getelementptr inbounds i32, ptr %a.bounds.slot.786, i32 1
  store i32 1, ptr %a1.last.addr.788
  %fat.data.789 = insertvalue {ptr, ptr} undef, ptr %t762, 0
  %fat.790 = insertvalue {ptr, ptr} %fat.data.789, ptr %a.bounds.slot.786, 1
  %a.data.791 = extractvalue {ptr, ptr} %fat.790, 0
  %a.bounds.792 = extractvalue {ptr, ptr} %fat.790, 1
  %a1.first.addr.793 = getelementptr inbounds i32, ptr %a.bounds.792, i32 0
  %a1.first.794 = load i32, ptr %a1.first.addr.793
  %a1.last.addr.795 = getelementptr inbounds i32, ptr %a.bounds.792, i32 1
  %a1.last.796 = load i32, ptr %a1.last.addr.795
  %t797 = sext i32 %a1.first.794 to i64
  %t798 = sext i32 %a1.last.796 to i64
  %t799 = sub i64 %t798, %t797
  %t800 = add i64 %t799, 1
  %t801 = icmp sgt i64 %t797, %t798
  %t802 = select i1 %t801, i64 0, i64 %t800
  %t803 = icmp slt i64 %t802, 0
  %t804 = select i1 %t803, i64 0, i64 %t802
  %t805 = mul i64 %t804, 94  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t761, ptr %a.data.791, i64 %t805, i1 false)
  store i1 true, ptr @note_routes__create_s2983952399.elab  ; Create body elaborated
  store i1 true, ptr @note_routes__show_s2983952399.elab  ; Show body elaborated
  store i1 true, ptr @note_routes__remove_s2983952399.elab  ; Remove body elaborated
  store i1 true, ptr @note_routes.elab  ; Note_Routes body elaborated
  ret void
}


define void @note_routes___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 3, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1058
L1060:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1059
L1058:
  br label %L1062
L1062:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L1063 [ i32 1, label %L1064 i32 2, label %L1065 i32 3, label %L1066 ]
L1066:
  store i32 2, ptr %t1
  invoke void @note_routes__trusted.finalize(ptr @note_routes__trusted)
          to label %L1067 unwind label %L1061
L1067:
  br label %L1062
L1065:
  store i32 1, ptr %t1
  invoke void @sparrow__strings__str_unbound.finalize(ptr @note_routes__database_url)
          to label %L1068 unwind label %L1061
L1068:
  br label %L1062
L1064:
  store i32 0, ptr %t1
  invoke void @sparrow__strings__str_unbound.finalize(ptr @note_routes__issuer_url)
          to label %L1069 unwind label %L1061
L1069:
  br label %L1062
L1061:
  %t12 = landingpad { ptr, i32 }
          cleanup
  br label %L1060
L1059:
  store i8 1, ptr @__finalize_failed
  br label %L1062
L1063:
  %t13 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L1070, label %L1071, !prof !0
L1070:
  br label %L1072
L1072:
  %t15 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t15)  ; a Finalize propagated an exception
  unreachable
L1071:
  ret void
}

; String constants
@note_routes.elab = linkonce_odr global i1 false
@note_routes__start_s4156967407.elab = linkonce_odr global i1 false
@note_routes__open_connection_s2335419486.elab = linkonce_odr global i1 false
@note_routes__close_connection_s2335419486.elab = linkonce_odr global i1 false
@note_routes__list_s2983952399.elab = linkonce_odr global i1 false
@note_routes__create_s2983952399.elab = linkonce_odr global i1 false
@note_routes__show_s2983952399.elab = linkonce_odr global i1 false
@note_routes__remove_s2983952399.elab = linkonce_odr global i1 false
@note_routes__database_ready_s3092824268.elab = linkonce_odr global i1 false
@note_routes__trusted__replace_s3431067449.elab = linkonce_odr global i1 false
@note_routes__trusted__mark_s2277500266.elab = linkonce_odr global i1 false
@note_routes__trusted__keys_s3780942240.elab = linkonce_odr global i1 false
@note_routes__trusted__fetched_s3240360202.elab = linkonce_odr global i1 false
@note_routes__fetch_keys_s2277500266.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [22 x i8] c"/.well-known/jwks.json", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [24 x i8] c"Accept: application/json", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [30 x i8] c"the issuer's keys were refused", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [6 x i8] c"status", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [36 x i8] c"the issuer's JWKS has no signing key", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [19 x i8] c"issuer keys fetched", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [4 x i8] c"keys", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [28 x i8] c"the issuer cannot be reached", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [7 x i8] c"problem", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@__ada_pool.note_routes__connection_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of note_routes__connection_access
@note_routes__database_s2452536810.elab = linkonce_odr global i1 false
@note_routes__send_error_s3479104604.elab = linkonce_odr global i1 false
@__rt_cbnd_1 = internal global i64 zeroinitializer
@.str14 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@note_routes__write_note_s2447189433.elab = linkonce_odr global i1 false
@.str15 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [4 x i8] c"text", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [4 x i8] c"body", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [7 x i8] c"created", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [7 x i8] c"created", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@note_routes__send_note_s2228705186.elab = linkonce_odr global i1 false
@__rt_cbnd_2 = internal global i64 zeroinitializer
@.str21 = private unnamed_addr constant [12 x i8] c"no such note", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@note_routes__caller_s4143826191.elab = linkonce_odr global i1 false
@.str22 = private unnamed_addr constant [13 x i8] c"Authorization", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [3 x i8] c"iss", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [3 x i8] c"aud", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [5 x i8] c"notes", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [3 x i8] c"sub", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [3 x i8] c"sub", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [16 x i8] c"WWW-Authenticate", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [6 x i8] c"Bearer", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [48 x i8] c"a valid bearer token from the issuer is required", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 48]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@__rt_cbnd_3 = internal global i64 zeroinitializer
@.str37 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@__rt_cbnd_4 = internal global i64 zeroinitializer
@__rt_cbnd_5 = internal global i64 zeroinitializer
@__rt_rec_6_size = internal global i64 0
@__rt_rec_6_off0 = internal global i64 0
@__rt_rec_6_off1 = internal global i64 0
@__rt_rec_6_off2 = internal global i64 0
@__rt_rec_6_off3 = internal global i64 0
@__rt_rec_6_off4 = internal global i64 0
@__rt_rec_6_off5 = internal global i64 0
@__rt_rec_6_off6 = internal global i64 0
@.str38 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [20 x i8] c"the body is not JSON", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [4 x i8] c"text", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [12 x i8] c"no such note", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [20 x i8] c"CREATE TABLE notes (", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [32 x i8] c"  id      bigserial PRIMARY KEY,", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [24 x i8] c"  owner   text NOT NULL,", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [24 x i8] c"  body    text NOT NULL,", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [46 x i8] c"  created timestamptz NOT NULL DEFAULT now());", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [48 x i8] c"CREATE INDEX notes_by_owner ON notes (owner, id)", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 48]  ; static bounds for 1 dims
@sparrow.elab = linkonce_odr global i1 false
@.str53 = private unnamed_addr constant [10 x i8] c"list_notes", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [7 x i8] c"SELECT ", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [55 x i8] c" FROM notes WHERE owner = $1 ORDER BY id DESC LIMIT 100", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 55]  ; static bounds for 1 dims
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [9 x i8] c"find_note", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [7 x i8] c"SELECT ", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [40 x i8] c" FROM notes WHERE owner = $1 AND id = $2", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 40]  ; static bounds for 1 dims
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [8 x i8] c"add_note", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [58 x i8] c"INSERT INTO notes (owner, body) VALUES ($1, $2) RETURNING ", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 58]  ; static bounds for 1 dims
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [11 x i8] c"delete_note", align 2
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [46 x i8] c"DELETE FROM notes WHERE owner = $1 AND id = $2", align 2
@.bnd66 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.bnd67 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [4 x i8] c"text", align 2
@.bnd68 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1466, label %L1465, !prof !1  ; stack extent probe
L1465:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1466
L1466:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1468, label %L1467, !prof !1
L1467:
  br label %L1469
L1469:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1468:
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
define linkonce_odr void @sparrow__jwt__key_sets__key_set.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 0  ; Entries
  call void @sparrow__jwt__key_sets__entry_vectors__core__vector.adjust(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__jwt__key_sets__key_set.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 0  ; Entries
  call void @sparrow__jwt__key_sets__entry_vectors__core__vector.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__client__response.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__client__response.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1672
L1674:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1673
L1672:
  invoke void @sparrow__client__finalize_s2589919862(ptr %t1)
          to label %L1676 unwind label %L1675
L1676:
  br label %L1677
L1675:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1674
L1673:
  store i8 1, ptr @__finalize_failed
  br label %L1677
L1677:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1678
L1680:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1679
L1678:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1682 unwind label %L1681
L1682:
  br label %L1683
L1681:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1680
L1679:
  store i8 1, ptr @__finalize_failed
  br label %L1683
L1683:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

define linkonce_odr void @sparrow__json__document.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t6 = alloca ptr  ; anonymous object
  store ptr null, ptr %t6
  %t11 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L1684
L1686:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L1685
L1684:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  invoke void @sparrow__json__initialize_s3745807643(ptr %t1)
          to label %L1688 unwind label %L1687
L1688:
  br label %L1689
L1687:
  %t7 = landingpad { ptr, i32 }
          cleanup
  br label %L1686
L1685:
  %t8 = call i64 @__ada_current_exception()
  %t9 = load ptr, ptr @__reported_detail
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L1690
L1692:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L1691
L1690:
  br label %L1694
L1694:
  %t13 = load i32, ptr %t2
  switch i32 %t13, label %L1695 [ i32 1, label %L1696 ]
L1696:
  store i32 0, ptr %t2
  %t14 = load ptr, ptr %t6
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L1697, label %L1694
L1697:
  store ptr null, ptr %t6
  br label %L1694
L1691:
  store i8 1, ptr @__finalize_failed
  br label %L1694
L1695:
  %t16 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L1698, label %L1699, !prof !0
L1698:
  br label %L1700
L1700:
  %t18 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t18)  ; a Finalize propagated an exception
  unreachable
L1699:
  store ptr %t9, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t8)  ; propagates after finalization
  unreachable
L1689:
  ret void
}

define linkonce_odr void @sparrow__json__document.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1701
L1703:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1702
L1701:
  invoke void @sparrow__json__finalize_s3745807643(ptr %t1)
          to label %L1705 unwind label %L1704
L1705:
  br label %L1706
L1704:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1703
L1702:
  store i8 1, ptr @__finalize_failed
  br label %L1706
L1706:
  ret void
}

define linkonce_odr void @sparrow__postgres__queries__parameter.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 1  ; Content
  call void @sparrow__strings__str_unbound.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @note_routes__trusted.initialize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 48  ; Current
  call void @sparrow__jwt__key_sets__key_set.adjust(ptr %t2)
  ret void
}

define linkonce_odr void @note_routes__trusted.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 48  ; Current
  call void @sparrow__jwt__key_sets__key_set.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__jwt__key_sets__entry_vectors__core__vector.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 4  ; Handle
  call void @sparrow__jwt__key_sets__entry_vectors__core__guard.adjust(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__jwt__key_sets__entry_vectors__core__vector.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 4  ; Handle
  call void @sparrow__jwt__key_sets__entry_vectors__core__guard.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__jwt__key_sets__entry_vectors__core__guard.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__jwt__key_sets__entry_vectors__core__adjust_s2652488339(ptr %t1)
  ret void
}

define linkonce_odr void @sparrow__jwt__key_sets__entry_vectors__core__guard.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1730
L1732:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1731
L1730:
  invoke void @sparrow__jwt__key_sets__entry_vectors__core__finalize_s2652488339(ptr %t1)
          to label %L1734 unwind label %L1733
L1734:
  br label %L1735
L1733:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1732
L1731:
  store i8 1, ptr @__finalize_failed
  br label %L1735
L1735:
  ret void
}
@sparrow__http__application_json = external global {ptr, ptr}  ; SEPARATE-boundary data
declare i312 @sparrow__postgres__queries__first_s2790885211(ptr nonnull readonly dereferenceable(39))  ; SEPARATE-boundary callee
declare i312 @sparrow__postgres__queries__next_s2283590239(ptr nonnull readonly dereferenceable(39), ptr nonnull readonly dereferenceable(39))  ; SEPARATE-boundary callee
declare i160 @sparrow__postgres__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare i160 @sparrow__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare ptr @sparrow__postgres__define_s3540504727({ptr, ptr}, {ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__client__finalize_s2589919862(ptr nonnull dereferenceable(1677))  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__json__initialize_s3745807643(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__json__finalize_s3745807643(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__jwt__key_sets__entry_vectors__core__adjust_s2652488339(ptr nonnull dereferenceable(12))  ; SEPARATE-boundary callee
declare void @sparrow__jwt__key_sets__entry_vectors__core__finalize_s2652488339(ptr nonnull dereferenceable(12))  ; SEPARATE-boundary callee
!7 = !{i16 1, i16 1025}
!8 = !{i16 100, i16 600}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
!11 = !{i32 0, i32 -2147483648}
