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

; ---- Collection chains: each node's second word is the address of
; the cell that points at it, the head's own for the first node ----
@__ada_chain_lock = linkonce_odr global i32 0
define linkonce_odr void @__ada_chain_link(ptr %head, ptr %node) nounwind {
entry:
  %shared.link = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.link = icmp ne i8 %shared.link, 0
  br i1 %guarded.link, label %spin.link, label %held.link
spin.link:
  %was.link = atomicrmw xchg ptr @__ada_chain_lock, i32 1 acquire, align 4
  %busy.link = icmp ne i32 %was.link, 0
  br i1 %busy.link, label %spin.link, label %held.link
held.link:
  %first = load ptr, ptr %head
  store ptr %first, ptr %node
  %cell = getelementptr inbounds i8, ptr %node, i64 8
  store ptr %head, ptr %cell
  %some = icmp ne ptr %first, null
  br i1 %some, label %behind, label %linked
behind:
  %first.cell = getelementptr inbounds i8, ptr %first, i64 8
  store ptr %node, ptr %first.cell
  br label %linked
linked:
  store ptr %node, ptr %head
  br i1 %guarded.link, label %unlock.link, label %done
unlock.link:
  store atomic i32 0, ptr @__ada_chain_lock release, align 4
  br label %done
done:
  ret void
}

; the newest node leaves the chain before it is finalized, so a
; Finalize that frees another node of the chain unlinks that one
; first; the node left behind points at itself, and unlinking it
; again changes nothing
define linkonce_odr ptr @__ada_chain_detach(ptr %head) nounwind {
entry:
  %shared.take = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.take = icmp ne i8 %shared.take, 0
  br i1 %guarded.take, label %spin.take, label %held.take
spin.take:
  %was.take = atomicrmw xchg ptr @__ada_chain_lock, i32 1 acquire, align 4
  %busy.take = icmp ne i32 %was.take, 0
  br i1 %busy.take, label %spin.take, label %held.take
held.take:
  %node = load ptr, ptr %head
  %some = icmp ne ptr %node, null
  br i1 %some, label %take, label %taken
take:
  %next = load ptr, ptr %node
  store ptr %next, ptr %head
  %more = icmp ne ptr %next, null
  br i1 %more, label %behind, label %alone
behind:
  %next.cell = getelementptr inbounds i8, ptr %next, i64 8
  store ptr %head, ptr %next.cell
  br label %alone
alone:
  store ptr null, ptr %node
  %cell = getelementptr inbounds i8, ptr %node, i64 8
  store ptr %node, ptr %cell
  br label %taken
taken:
  %got = phi ptr [ null, %held.take ], [ %node, %alone ]
  br i1 %guarded.take, label %unlock.take, label %done
unlock.take:
  store atomic i32 0, ptr @__ada_chain_lock release, align 4
  br label %done
done:
  ret ptr %got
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
@__exc.sparrow__valkey__connection_error = linkonce_odr constant [32 x i8] c"SPARROW.VALKEY.CONNECTION_ERROR\00"
@__exc.sparrow__valkey__command_error = linkonce_odr constant [29 x i8] c"SPARROW.VALKEY.COMMAND_ERROR\00"



; External Ada subprogram declarations
declare ptr @sparrow__valkey__pools__new_pool_s3074614369(ptr nonnull readonly dereferenceable(109), i32)
declare void @sparrow__valkey__pools__with_connection_s2525652881(ptr, {ptr, ptr})
declare void @sparrow__valkey__pools__read_replies_s3557550934(ptr nonnull dereferenceable(538))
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

  ; [sparrow-valkey-sessions.adb:10:4]
  ; CONST Delete_User_Script : {ptr, ptr}
@sparrow__valkey__sessions__delete_user_script = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-valkey-sessions.adb:19:4]
  ; VAR Ptr_Valkey_Table__COLLECTION : ptr
@sparrow__valkey__sessions__ptr_valkey_table__collection = global ptr null, align 8

; ============================================================
; FUNCTION Table
  ; [sparrow-valkey-sessions.adb:27:4]
; ============================================================
define ptr @sparrow__valkey__sessions__table_s3537605759({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2, {ptr, ptr} %p3) personality ptr @__ada_personality {
entry:
  %url_s12644 = alloca {ptr, ptr}
  %prefix_s12645 = alloca {ptr, ptr}
  %connections_s12646 = alloca i32
  %trust_file_s12647 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %state_s12648 = alloca ptr, align 8
  %t11 = alloca [32 x i8]  ; record aggregate
  %t17 = alloca ptr  ; anonymous object
  store ptr null, ptr %t17
  %t23 = alloca ptr  ; anonymous object
  store ptr null, ptr %t23
  %t24 = alloca ptr  ; anonymous object
  store ptr null, ptr %t24
  %t41 = alloca ptr
  %t51 = alloca ptr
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
  store {ptr, ptr} %p0, ptr %url_s12644
  store {ptr, ptr} %p1, ptr %prefix_s12645
  store i32 %p2, ptr %connections_s12646
  store {ptr, ptr} %p3, ptr %trust_file_s12647
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L3
L5:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L4
L3:
  ; [sparrow-valkey-sessions.adb:33:7]
  ; CONST State : ptr
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  ; apply New_Pool (function)
  ; apply Server_At (function)
  %t13 = load {ptr, ptr}, ptr %url_s12644
  %t14 = load {ptr, ptr}, ptr %trust_file_s12647
  %t15 = add i32 0, 5000
  %t16 = invoke ptr @sparrow__valkey__server_at_s2588335536({ptr, ptr} %t13, {ptr, ptr} %t14, i32 %t15)
          to label %L7 unwind label %L6
L7:
  store ptr %t16, ptr %t17
  store i32 1, ptr %t7
  %t18 = load i32, ptr %connections_s12646
  %t19 = invoke ptr @sparrow__valkey__pools__new_pool_s3074614369(ptr %t16, i32 %t18)
          to label %L8 unwind label %L6
L8:
  store ptr %t19, ptr %t12
  %t20 = getelementptr i8, ptr %t11, i64 8  ; field
  ; apply To_Str_Unbound (function)
  %t21 = load {ptr, ptr}, ptr %prefix_s12645
  %t22 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t21)
          to label %L9 unwind label %L6
L9:
  store ptr %t22, ptr %t23
  store i32 2, ptr %t7
  call void @llvm.memcpy.p0.p0.i64(ptr %t20, ptr %t22, i64 24, i1 false)
  store ptr null, ptr %t23
  store i32 1, ptr %t7
  store ptr %t11, ptr %t24
  store i32 2, ptr %t7
  %t25 = add i32 0, 0  ; static level
  %t26 = add i32 0, 0  ; static level
  %t27 = icmp sgt i32 %t25, %t26
  br i1 %t27, label %L10, label %L11, !prof !0
L10:
  %t28 = ptrtoint ptr @__exc.program_error to i64
  %t29 = inttoptr i64 %t28 to ptr
  store ptr %t29, ptr @__current_exception  ; accessibility check
  %t30 = load ptr, ptr @__pending_detail
  store ptr %t30, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L11:
  %t32 = add i64 32, 16  ; collection node
  %t33 = invoke ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__valkey__sessions__ptr_valkey_table, i64 %t32)  ; collection pool
          to label %L12 unwind label %L6
L12:
  call void @__ada_chain_link (ptr @sparrow__valkey__sessions__ptr_valkey_table__collection, ptr %t33)
  %t35 = getelementptr i8, ptr %t33, i64 16
  call void @llvm.memmove.p0.p0.i64(ptr %t35, ptr %t11, i64 32, i1 false)
  store ptr null, ptr %t24
  store i32 1, ptr %t7
  store ptr %t35, ptr %state_s12648
  br label %L13
L6:
  %t37 = landingpad { ptr, i32 }
          cleanup
  br label %L5
L4:
  %t38 = call i64 @__ada_current_exception()
  %t39 = load ptr, ptr @__reported_detail
  %t40 = call ptr @__ada_master_current()
  store ptr %t40, ptr %t41
  br label %L14
L16:
  %t42 = load ptr, ptr %t41
  call void @__ada_master_unwind(ptr %t42)
  br label %L15
L14:
  br label %L18
L18:
  %t43 = load i32, ptr %t7
  switch i32 %t43, label %L19 [ i32 1, label %L20 ]
L20:
  store i32 0, ptr %t7
  %t44 = load ptr, ptr %t17
  %t45 = icmp ne ptr %t44, null
  br i1 %t45, label %L21, label %L18
L21:
  store ptr null, ptr %t17
  invoke void @sparrow__valkey__server.finalize(ptr %t44)
          to label %L22 unwind label %L17
L22:
  br label %L18
L17:
  %t46 = landingpad { ptr, i32 }
          cleanup
  br label %L16
L15:
  store i8 1, ptr @__finalize_failed
  br label %L18
L19:
  %t47 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L23, label %L24, !prof !0
L23:
  br label %L25
L25:
  %t49 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t49)  ; a Finalize propagated an exception
  unreachable
L24:
  store ptr %t39, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t38)  ; propagates after finalization
  unreachable
L13:
  %t50 = call ptr @__ada_master_current()
  store ptr %t50, ptr %t51
  br label %L26
L28:
  %t52 = load ptr, ptr %t51
  call void @__ada_master_unwind(ptr %t52)
  br label %L27
L26:
  br label %L30
L30:
  %t53 = load i32, ptr %t7
  switch i32 %t53, label %L31 [ i32 1, label %L32 ]
L32:
  store i32 0, ptr %t7
  %t54 = load ptr, ptr %t17
  %t55 = icmp ne ptr %t54, null
  br i1 %t55, label %L33, label %L30
L33:
  store ptr null, ptr %t17
  invoke void @sparrow__valkey__server.finalize(ptr %t54)
          to label %L34 unwind label %L29
L34:
  br label %L30
L29:
  %t56 = landingpad { ptr, i32 }
          cleanup
  br label %L28
L27:
  store i8 1, ptr @__finalize_failed
  br label %L30
L31:
  %t57 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L35, label %L36, !prof !0
L35:
  br label %L25  ; a Finalize propagated an exception
L36:
  ; [sparrow-valkey-sessions.adb:37:7]
  ; RETURN from Table
  %t60 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__stores__session_table_access, i64 72)  ; collection pool
  %t61 = getelementptr i8, ptr %t60, i64 0  ; field
  %t63 = load ptr, ptr %state_s12648
  %t64 = icmp eq ptr %t63, null
  br i1 %t64, label %L37, label %L38, !prof !0
L37:
  br label %L39
L39:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t65)  ; access check (null dereference)
  unreachable
L38:
  %t62 = ptrtoint ptr %t63 to i64  ; 'ADDRESS (component)
  store i64 %t62, ptr %t61
  %t66 = getelementptr i8, ptr %t60, i64 8  ; field
  %t67 = getelementptr i8, ptr @sparrow__valkey__sessions__read_s3009750785.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t67, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t66
  %t70 = getelementptr i8, ptr %t60, i64 24  ; field
  %t71 = getelementptr i8, ptr @sparrow__valkey__sessions__write_s3295467566.link, i64 0  ; 'Access
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t71, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr null, 1
  store {ptr, ptr} %fat.73, ptr %t70
  %t74 = getelementptr i8, ptr %t60, i64 40  ; field
  %t75 = getelementptr i8, ptr @sparrow__valkey__sessions__delete_s2813789939.link, i64 0  ; 'Access
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %t75, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr null, 1
  store {ptr, ptr} %fat.77, ptr %t74
  %t78 = getelementptr i8, ptr %t60, i64 56  ; field
  %t79 = getelementptr i8, ptr @sparrow__valkey__sessions__delete_user_s2813789939.link, i64 0  ; 'Access
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %t79, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr null, 1
  store {ptr, ptr} %fat.81, ptr %t78
  %t82 = add i32 0, 0  ; static level
  %t83 = add i32 0, 0  ; static level
  %t84 = icmp sgt i32 %t82, %t83
  %t85 = select i1 %t84, i32 %t82, i32 %t83  ; the deeper of the two levels
  %t86 = add i32 0, 0  ; static level
  %t87 = icmp sgt i32 %t85, %t86
  %t88 = select i1 %t87, i32 %t85, i32 %t86  ; the deeper of the two levels
  %t89 = add i32 0, 0  ; static level
  %t90 = icmp sgt i32 %t88, %t89
  %t91 = select i1 %t90, i32 %t88, i32 %t89  ; the deeper of the two levels
  %t92 = add i32 0, 0  ; static level
  %t93 = icmp sgt i32 %t91, %t92
  br i1 %t93, label %L40, label %L41, !prof !0
L40:
  br label %L25  ; accessibility check
L41:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret ptr %t60
}


; ============================================================
; FUNCTION Session_Key
  ; [sparrow-valkey-sessions.adb:44:4]
; ============================================================
define {ptr, ptr} @sparrow__valkey__sessions__session_key_s3334381628(ptr nonnull readonly dereferenceable(32) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %id_s12651 = alloca {ptr, ptr}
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
  %this_s12650 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %id_s12651
  ; [sparrow-valkey-sessions.adb:45:41]
  ; RETURN from Session_Key
  ; apply To_Str (function)
  %t6 = getelementptr i8, ptr %this_s12650, i64 8  ; field
  %t7 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t6)
  %t8 = getelementptr [8 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t11 = load {ptr, ptr}, ptr %id_s12651
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %t11, 0
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = sext i32 %a1.first.20 to i64
  %t37 = sext i32 %a1.last.22 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = add i64 %t35, %t41
  %t43 = sext i32 %a1.first.26 to i64
  %t44 = sext i32 %a1.last.28 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t35, 0
  %t51 = select i1 %t50, i32 %a1.first.20, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = icmp eq i64 %t42, 0
  %t53 = select i1 %t52, i32 %a1.first.26, i32 %t51  ; result low (null-left → right's low)
  %t54 = sext i32 %t53 to i64
  %t55 = add i64 %t54, %t49
  %t56 = sub i64 %t55, 1  ; low + total_len - 1
  %t57 = sext i32 %a1.last.28 to i64
  %t58 = select i1 %t52, i64 %t57, i64 %t56  ; result high (null-left → right's high)
  %t59 = icmp ne i64 %t49, 0
  %t61 = sext i32 2147483647 to i64
  %t62 = icmp sgt i64 %t58, %t61
  %t63 = and i1 %t62, %t59  ; upper-bound check (non-null result)
  br i1 %t63, label %L44, label %L45, !prof !0
L44:
  br label %L46
L46:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; catenation result upper bound exceeds index subtype
  unreachable
L45:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t35, i1 false)
  %t68 = getelementptr i8, ptr %a.data.67, i64 %t35
  call void @llvm.memcpy.p0.p0.i64(ptr %t68, ptr %a.data.23, i64 %t41, i1 false)
  %t69 = add i64 %t35, %t41  ; past operand 2
  %t70 = getelementptr i8, ptr %a.data.67, i64 %t69
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.29, i64 %t48, i1 false)
  %t71 = trunc i64 %t58 to i32
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  store i32 %t53, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  store i32 %t71, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; FUNCTION User_Key
  ; [sparrow-valkey-sessions.adb:47:4]
; ============================================================
define {ptr, ptr} @sparrow__valkey__sessions__user_key_s3334381628(ptr nonnull readonly dereferenceable(32) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %user_s12654 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L48, label %L47, !prof !1  ; stack extent probe
L47:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L48
L48:
  %this_s12653 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %user_s12654
  ; [sparrow-valkey-sessions.adb:48:38]
  ; RETURN from User_Key
  ; apply To_Str (function)
  %t6 = getelementptr i8, ptr %this_s12653, i64 8  ; field
  %t7 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t6)
  %t8 = getelementptr [5 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %t11 = load {ptr, ptr}, ptr %user_s12654
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %t11, 0
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = sext i32 %a1.first.20 to i64
  %t37 = sext i32 %a1.last.22 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = add i64 %t35, %t41
  %t43 = sext i32 %a1.first.26 to i64
  %t44 = sext i32 %a1.last.28 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t35, 0
  %t51 = select i1 %t50, i32 %a1.first.20, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = icmp eq i64 %t42, 0
  %t53 = select i1 %t52, i32 %a1.first.26, i32 %t51  ; result low (null-left → right's low)
  %t54 = sext i32 %t53 to i64
  %t55 = add i64 %t54, %t49
  %t56 = sub i64 %t55, 1  ; low + total_len - 1
  %t57 = sext i32 %a1.last.28 to i64
  %t58 = select i1 %t52, i64 %t57, i64 %t56  ; result high (null-left → right's high)
  %t59 = icmp ne i64 %t49, 0
  %t61 = sext i32 2147483647 to i64
  %t62 = icmp sgt i64 %t58, %t61
  %t63 = and i1 %t62, %t59  ; upper-bound check (non-null result)
  br i1 %t63, label %L49, label %L50, !prof !0
L49:
  br label %L51
L51:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; catenation result upper bound exceeds index subtype
  unreachable
L50:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t35, i1 false)
  %t68 = getelementptr i8, ptr %a.data.67, i64 %t35
  call void @llvm.memcpy.p0.p0.i64(ptr %t68, ptr %a.data.23, i64 %t41, i1 false)
  %t69 = add i64 %t35, %t41  ; past operand 2
  %t70 = getelementptr i8, ptr %a.data.67, i64 %t69
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.29, i64 %t48, i1 false)
  %t71 = trunc i64 %t58 to i32
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  store i32 %t53, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  store i32 %t71, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; FUNCTION Read
  ; [sparrow-valkey-sessions.adb:50:4]
; ============================================================
define {ptr, ptr} @sparrow__valkey__sessions__read_s3009750785(i64 %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 96, align 16
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t10 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %result_s12659 = getelementptr i8, ptr %__frame_base, i64 64  ; Result in the activation record
  %t71 = alloca ptr
  %t86 = alloca ptr
  %t96 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L53, label %L52, !prof !1  ; stack extent probe
L52:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L53
L53:
  ; Frame for nested function access
  %context_s12655 = getelementptr i8, ptr %__frame_base, i64 0
  store i64 %p0, ptr %context_s12655
  %id_s12656 = getelementptr i8, ptr %__frame_base, i64 8
  store {ptr, ptr} %p1, ptr %id_s12656
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L54
L56:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L55
L54:
  %this__renamed_addr_s12657 = getelementptr i8, ptr %__frame_base, i64 24  ; renamed address slot in frame
  ; apply To_Table (function)
  %t9 = load i64, ptr %context_s12655
  store i64 %t9, ptr %t10  ; UC src
  %t11 = load ptr, ptr %t10  ; UC dst
  %t12 = icmp eq ptr %t11, null
  br i1 %t12, label %L58, label %L59, !prof !0
L58:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  %t14 = inttoptr i64 %t13 to ptr
  store ptr %t14, ptr @__current_exception  ; access check (null dereference)
  %t15 = load ptr, ptr @__pending_detail
  store ptr %t15, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L56
L59:
  store ptr %t11, ptr %this__renamed_addr_s12657
  ; [sparrow-valkey-sessions.adb:52:7]
  ; VAR Result : ptr
  %t16 = getelementptr i8, ptr %result_s12659, i64 0
  call void @llvm.memset.p0.i64(ptr %t16, i8 0, i64 24, i1 false)  ; defaults
  %t17 = getelementptr i8, ptr %result_s12659, i64 0
  %t18 = inttoptr i64 0 to ptr
  %t19 = getelementptr i8, ptr %t17, i64 4  ; Data default
  %t21 = icmp eq ptr %t18, null
  br i1 %t21, label %L61, label %L60
L60:
  %t22 = load {ptr, ptr}, ptr %t18
  br label %L62
L61:
  br label %L62
L62:
  %t20 = phi {ptr, ptr} [ %t22, %L60 ], [ zeroinitializer, %L61 ]
  store {ptr, ptr} %t20, ptr %t19
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L64, label %L63, !prof !1
L63:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; bound check
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L56
L64:
  %t32 = getelementptr i8, ptr %t17, i64 20  ; Last default
  store i32 %t23, ptr %t32
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12659)
          to label %L65 unwind label %L57
L65:
  store i32 1, ptr %t5
  store i1 true, ptr @action_s12660.elab  ; Action body elaborated
  ; [sparrow-valkey-sessions.adb:59:7]
  ; CALL With_Connection
  ; apply With_Connection (procedure)
  %t34 = load ptr, ptr %this__renamed_addr_s12657  ; renamed address
  %t35 = getelementptr i8, ptr %t34, i64 0  ; field
  %t36 = load ptr, ptr %t35  ; .Links
  %t37 = icmp eq ptr %t36, null
  br i1 %t37, label %L66, label %L67, !prof !0
L66:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  %t39 = inttoptr i64 %t38 to ptr
  store ptr %t39, ptr @__current_exception  ; access check (null exclusion)
  %t40 = load ptr, ptr @__pending_detail
  store ptr %t40, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L56
L67:
  %t41 = getelementptr i8, ptr @action_s12660, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %__frame_base, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t45 = icmp eq ptr %a.data, null
  br i1 %t45, label %L68, label %L69, !prof !0
L68:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  %t47 = inttoptr i64 %t46 to ptr
  store ptr %t47, ptr @__current_exception  ; access check (null exclusion)
  %t48 = load ptr, ptr @__pending_detail
  store ptr %t48, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L56
L69:
  invoke void @sparrow__valkey__pools__with_connection_s2525652881(ptr %t36, {ptr, ptr} %fat)
          to label %L70 unwind label %L57
L70:
  ; [sparrow-valkey-sessions.adb:60:7]
  ; RETURN from Read
  ; apply To_Str (function)
  %t50 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12659)
          to label %L71 unwind label %L57
L71:
  %a.data.51 = extractvalue {ptr, ptr} %t50, 0
  %a.bounds = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t57 = sext i32 %a1.first to i64
  %t58 = sext i32 %a1.last to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = mul i64 %t62, 1
  %a.block.bytes = add i64 %t63, 8  ; bounds and elements together
  %a.bounds.65 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L72 unwind label %L57
L72:
  %a.data.66 = getelementptr i8, ptr %a.bounds.65, i64 8
  %a.bounds.67 = extractvalue {ptr, ptr} %t50, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.65, ptr %a.bounds.67, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.66, ptr %a.data.51, i64 %t63, i1 false)
  %fat.data.68 = insertvalue {ptr, ptr} undef, ptr %a.data.66, 0
  %fat.69 = insertvalue {ptr, ptr} %fat.data.68, ptr %a.bounds.65, 1
  %t70 = call ptr @__ada_master_current()
  store ptr %t70, ptr %t71
  br label %L73
L75:
  %t72 = load ptr, ptr %t71
  call void @__ada_master_unwind(ptr %t72)
  br label %L74
L73:
  br label %L77
L77:
  %t73 = load i32, ptr %t5
  switch i32 %t73, label %L78 [ i32 1, label %L79 ]
L79:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12659)
          to label %L80 unwind label %L76
L80:
  br label %L77
L76:
  %t76 = landingpad { ptr, i32 }
          cleanup
  br label %L75
L74:
  store i8 1, ptr @__finalize_failed
  br label %L77
L78:
  %t77 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t78 = icmp ne i8 %t77, 0
  br i1 %t78, label %L81, label %L82, !prof !0
L81:
  %t79 = ptrtoint ptr @__exc.program_error to i64
  %t80 = inttoptr i64 %t79 to ptr
  store ptr %t80, ptr @__current_exception  ; a Finalize propagated an exception
  %t81 = load ptr, ptr @__pending_detail
  store ptr %t81, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L56
L82:
  ret {ptr, ptr} %fat.69
L57:
  %t82 = landingpad { ptr, i32 }
          cleanup
  br label %L56
L55:
  %t83 = call i64 @__ada_current_exception()
  %t84 = load ptr, ptr @__reported_detail
  %t85 = call ptr @__ada_master_current()
  store ptr %t85, ptr %t86
  br label %L84
L86:
  %t87 = load ptr, ptr %t86
  call void @__ada_master_unwind(ptr %t87)
  br label %L85
L84:
  br label %L88
L88:
  %t88 = load i32, ptr %t5
  switch i32 %t88, label %L89 [ i32 1, label %L90 ]
L90:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12659)
          to label %L91 unwind label %L87
L91:
  br label %L88
L87:
  %t91 = landingpad { ptr, i32 }
          cleanup
  br label %L86
L85:
  store i8 1, ptr @__finalize_failed
  br label %L88
L89:
  %t92 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L92, label %L93, !prof !0
L92:
  br label %L94
L94:
  %t94 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t94)  ; a Finalize propagated an exception
  unreachable
L93:
  store ptr %t84, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t83)  ; propagates after finalization
  unreachable
L83:
  %t95 = call ptr @__ada_master_current()
  store ptr %t95, ptr %t96
  br label %L95
L97:
  %t97 = load ptr, ptr %t96
  call void @__ada_master_unwind(ptr %t97)
  br label %L96
L95:
  br label %L99
L99:
  %t98 = load i32, ptr %t5
  switch i32 %t98, label %L100 [ i32 1, label %L101 ]
L101:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12659)
          to label %L102 unwind label %L98
L102:
  br label %L99
L98:
  %t101 = landingpad { ptr, i32 }
          cleanup
  br label %L97
L96:
  store i8 1, ptr @__finalize_failed
  br label %L99
L100:
  %t102 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t103 = icmp ne i8 %t102, 0
  br i1 %t103, label %L103, label %L104, !prof !0
L103:
  br label %L94  ; a Finalize propagated an exception
L104:
  br label %L94  ; missing return
}


; ============================================================
; PROCEDURE Action (nested)
  ; [sparrow-valkey-sessions.adb:54:7]
; ============================================================
define void @action_s12660(ptr %__parent_frame, ptr nonnull noalias dereferenceable(538) %p0) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t21 = alloca ptr  ; anonymous object
  store ptr null, ptr %t21
  %t24 = alloca ptr
  %t36 = alloca ptr
  %t46 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L106, label %L105, !prof !1  ; stack extent probe
L105:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L106
L106:
  %__frame.context_s12655 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.id_s12656 = getelementptr i8, ptr %__parent_frame, i64 8
  %__frame.this__renamed_addr_s12657 = getelementptr i8, ptr %__parent_frame, i64 24
  %__frame.this_s12658 = getelementptr i8, ptr %__parent_frame, i64 32
  %__frame.result_s12659 = getelementptr i8, ptr %__parent_frame, i64 64
  %link_s12661 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L107
L109:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L108
L107:
  ; [sparrow-valkey-sessions.adb:56:10]
  ; ASSIGN Result :=
  ; apply To_Str_Unbound (function)
  ; apply Get (function)
  ; apply Session_Key (function)
  %t13 = load ptr, ptr %__frame.this__renamed_addr_s12657  ; renamed address
  %t14 = load {ptr, ptr}, ptr %__frame.id_s12656
  %t15 = invoke {ptr, ptr} @sparrow__valkey__sessions__session_key_s3334381628(ptr %t13, {ptr, ptr} %t14)
          to label %L111 unwind label %L110
L111:
  %t16 = getelementptr [0 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %t19 = invoke {ptr, ptr} @sparrow__valkey__get_s3724478544(ptr %link_s12661, {ptr, ptr} %t15, {ptr, ptr} %fat)
          to label %L112 unwind label %L110
L112:
  %t20 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t19)
          to label %L113 unwind label %L110
L113:
  store ptr %t20, ptr %t21
  store i32 1, ptr %t7
  %t23 = call ptr @__ada_master_current()
  store ptr %t23, ptr %t24
  br label %L114
L116:
  %t25 = load ptr, ptr %t24
  call void @__ada_master_unwind(ptr %t25)
  br label %L115
L114:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %__frame.result_s12659)
          to label %L118 unwind label %L117
L118:
  call void @llvm.memcpy.p0.p0.i64(ptr %__frame.result_s12659, ptr %t20, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %__frame.result_s12659)
          to label %L119 unwind label %L117
L119:
  br label %L120
L117:
  %t26 = landingpad { ptr, i32 }
          cleanup
  br label %L116
L115:
  store i8 1, ptr @__finalize_failed
  br label %L120
L120:
  %t27 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L121, label %L122, !prof !0
L121:
  %t29 = ptrtoint ptr @__exc.program_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L109
L122:
  br label %L123
L110:
  %t32 = landingpad { ptr, i32 }
          cleanup
  br label %L109
L108:
  %t33 = call i64 @__ada_current_exception()
  %t34 = load ptr, ptr @__reported_detail
  %t35 = call ptr @__ada_master_current()
  store ptr %t35, ptr %t36
  br label %L124
L126:
  %t37 = load ptr, ptr %t36
  call void @__ada_master_unwind(ptr %t37)
  br label %L125
L124:
  br label %L128
L128:
  %t38 = load i32, ptr %t7
  switch i32 %t38, label %L129 [ i32 1, label %L130 ]
L130:
  store i32 0, ptr %t7
  %t39 = load ptr, ptr %t21
  %t40 = icmp ne ptr %t39, null
  br i1 %t40, label %L131, label %L128
L131:
  store ptr null, ptr %t21
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t39)
          to label %L132 unwind label %L127
L132:
  br label %L128
L127:
  %t41 = landingpad { ptr, i32 }
          cleanup
  br label %L126
L125:
  store i8 1, ptr @__finalize_failed
  br label %L128
L129:
  %t42 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L133, label %L134, !prof !0
L133:
  br label %L135
L135:
  %t44 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t44)  ; a Finalize propagated an exception
  unreachable
L134:
  store ptr %t34, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t33)  ; propagates after finalization
  unreachable
L123:
  %t45 = call ptr @__ada_master_current()
  store ptr %t45, ptr %t46
  br label %L136
L138:
  %t47 = load ptr, ptr %t46
  call void @__ada_master_unwind(ptr %t47)
  br label %L137
L136:
  br label %L140
L140:
  %t48 = load i32, ptr %t7
  switch i32 %t48, label %L141 [ i32 1, label %L142 ]
L142:
  store i32 0, ptr %t7
  %t49 = load ptr, ptr %t21
  %t50 = icmp ne ptr %t49, null
  br i1 %t50, label %L143, label %L140
L143:
  store ptr null, ptr %t21
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t49)
          to label %L144 unwind label %L139
L144:
  br label %L140
L139:
  %t51 = landingpad { ptr, i32 }
          cleanup
  br label %L138
L137:
  store i8 1, ptr @__finalize_failed
  br label %L140
L141:
  %t52 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L145, label %L146, !prof !0
L145:
  br label %L135  ; a Finalize propagated an exception
L146:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Write
  ; [sparrow-valkey-sessions.adb:63:4]
; ============================================================
define void @sparrow__valkey__sessions__write_s3295467566(i64 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i64 %p4) {
entry:
  %__frame_base = alloca i8, i64 112, align 16
  %expires_s12666 = alloca i64
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %ends_s12669 = getelementptr i8, ptr %__frame_base, i64 96  ; Ends in the activation record
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L148, label %L147, !prof !1  ; stack extent probe
L147:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L148
L148:
  ; Frame for nested function access
  %context_s12662 = getelementptr i8, ptr %__frame_base, i64 0
  store i64 %p0, ptr %context_s12662
  %id_s12663 = getelementptr i8, ptr %__frame_base, i64 8
  store {ptr, ptr} %p1, ptr %id_s12663
  %user_s12664 = getelementptr i8, ptr %__frame_base, i64 24
  store {ptr, ptr} %p2, ptr %user_s12664
  %data_s12665 = getelementptr i8, ptr %__frame_base, i64 40
  store {ptr, ptr} %p3, ptr %data_s12665
  store i64 %p4, ptr %expires_s12666
  %this__renamed_addr_s12667 = getelementptr i8, ptr %__frame_base, i64 56  ; renamed address slot in frame
  ; apply To_Table (function)
  %t5 = load i64, ptr %context_s12662
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L149, label %L150, !prof !0
L149:
  br label %L151
L151:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L150:
  store ptr %t7, ptr %this__renamed_addr_s12667
  ; [sparrow-valkey-sessions.adb:65:7]
  ; CONST Ends : i64
  %t11 = load i64, ptr %expires_s12666
  %t12 = add i32 0, 1
  %t13 = sext i32 %t12 to i64
  %t14 = icmp sgt i64 %t11, %t13
  %t10 = select i1 %t14, i64 %t11, i64 %t13  ; 'MAX
  store i64 %t10, ptr %ends_s12669
  store i1 true, ptr @action_s12670.elab  ; Action body elaborated
  ; [sparrow-valkey-sessions.adb:81:7]
  ; CALL With_Connection
  ; apply With_Connection (procedure)
  %t15 = load ptr, ptr %this__renamed_addr_s12667  ; renamed address
  %t16 = getelementptr i8, ptr %t15, i64 0  ; field
  %t17 = load ptr, ptr %t16  ; .Links
  %t18 = icmp eq ptr %t17, null
  br i1 %t18, label %L152, label %L153, !prof !0
L152:
  br label %L151  ; access check (null exclusion)
L153:
  %t19 = getelementptr i8, ptr @action_s12670, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %__frame_base, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t23 = icmp eq ptr %a.data, null
  br i1 %t23, label %L154, label %L155, !prof !0
L154:
  br label %L151  ; access check (null exclusion)
L155:
  call void @sparrow__valkey__pools__with_connection_s2525652881(ptr %t17, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; PROCEDURE Action (nested)
  ; [sparrow-valkey-sessions.adb:67:7]
; ============================================================
define void @action_s12670(ptr %__parent_frame, ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t55 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L157, label %L156, !prof !1  ; stack extent probe
L156:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L157
L157:
  %__frame.context_s12662 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.id_s12663 = getelementptr i8, ptr %__parent_frame, i64 8
  %__frame.user_s12664 = getelementptr i8, ptr %__parent_frame, i64 24
  %__frame.data_s12665 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.this__renamed_addr_s12667 = getelementptr i8, ptr %__parent_frame, i64 56
  %__frame.this_s12668 = getelementptr i8, ptr %__parent_frame, i64 64
  %__frame.ends_s12669 = getelementptr i8, ptr %__parent_frame, i64 96
  %link_s12671 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey-sessions.adb:69:10]
  ; CALL Start
  ; apply Start (procedure)
  %t8 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  call void @sparrow__valkey__start_s3122384204(ptr %link_s12671, {ptr, ptr} %fat)
  ; [sparrow-valkey-sessions.adb:69:31]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Session_Key (function)
  %t12 = load ptr, ptr %__frame.this__renamed_addr_s12667  ; renamed address
  %t13 = load {ptr, ptr}, ptr %__frame.id_s12663
  %t14 = call {ptr, ptr} @sparrow__valkey__sessions__session_key_s3334381628(ptr %t12, {ptr, ptr} %t13)
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %t14)
  ; [sparrow-valkey-sessions.adb:69:67]
  ; CALL Add
  ; apply Add (procedure)
  %t16 = load {ptr, ptr}, ptr %__frame.data_s12665
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %t16)
  ; [sparrow-valkey-sessions.adb:70:10]
  ; CALL Add
  ; apply Add (procedure)
  %t18 = getelementptr [4 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.19 = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat.20 = insertvalue {ptr, ptr} %fat.data.19, ptr @.bnd5, 1
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %fat.20)
  ; [sparrow-valkey-sessions.adb:70:30]
  ; CALL Add
  ; apply Add (procedure)
  %t22 = load i64, ptr %__frame.ends_s12669
  call void @sparrow__valkey__add_s2330552799(ptr %link_s12671, i64 %t22)
  ; [sparrow-valkey-sessions.adb:71:10]
  ; IF statement
  ; -- evaluate condition
  %t23 = load {ptr, ptr}, ptr %__frame.user_s12664
  %t24 = getelementptr [0 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr @.bnd6, 1
  %a.bounds = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t32 = sext i32 %a1.first to i64
  %t33 = sext i32 %a1.last to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %a.bounds.38 = extractvalue {ptr, ptr} %fat.26, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = sext i32 %a1.first.40 to i64
  %t44 = sext i32 %a1.last.42 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = icmp eq i64 %t37, %t48
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.data.51 = extractvalue {ptr, ptr} %fat.26, 0
  %t52 = icmp eq i64 %t37, 0
  %t53 = icmp eq i64 %t48, 0
  %t54 = and i1 %t52, %t53
  store i1 %t49, ptr %t55
  br i1 %t49, label %L159, label %L160
L159:
  %t56 = call i32 @memcmp (ptr %a.data, ptr %a.data.51, i64 %t37)
  %t57 = icmp eq i32 %t56, 0
  store i1 %t57, ptr %t55
  br label %L160
L160:
  %t58 = load i1, ptr %t55
  %t59 = or i1 %t54, %t58
  %t60 = xor i1 %t59, 1
  %t61 = zext i1 %t60 to i8
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L161, label %L162  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L161:
  ; [sparrow-valkey-sessions.adb:74:13]
  ; CALL Start
  ; apply Start (procedure)
  %t64 = getelementptr [4 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr @.bnd7, 1
  call void @sparrow__valkey__start_s3122384204(ptr %link_s12671, {ptr, ptr} %fat.66)
  ; [sparrow-valkey-sessions.adb:74:35]
  ; CALL Add
  ; apply Add (procedure)
  ; apply User_Key (function)
  %t68 = load ptr, ptr %__frame.this__renamed_addr_s12667  ; renamed address
  %t69 = load {ptr, ptr}, ptr %__frame.user_s12664
  %t70 = call {ptr, ptr} @sparrow__valkey__sessions__user_key_s3334381628(ptr %t68, {ptr, ptr} %t69)
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %t70)
  ; [sparrow-valkey-sessions.adb:74:70]
  ; CALL Add
  ; apply Add (procedure)
  %t72 = load {ptr, ptr}, ptr %__frame.id_s12663
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %t72)
  ; [sparrow-valkey-sessions.adb:75:13]
  ; CALL Start
  ; apply Start (procedure)
  %t74 = getelementptr [8 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd8, 1
  call void @sparrow__valkey__start_s3122384204(ptr %link_s12671, {ptr, ptr} %fat.76)
  ; [sparrow-valkey-sessions.adb:75:39]
  ; CALL Add
  ; apply Add (procedure)
  ; apply User_Key (function)
  %t78 = load ptr, ptr %__frame.this__renamed_addr_s12667  ; renamed address
  %t79 = load {ptr, ptr}, ptr %__frame.user_s12664
  %t80 = call {ptr, ptr} @sparrow__valkey__sessions__user_key_s3334381628(ptr %t78, {ptr, ptr} %t79)
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %t80)
  ; [sparrow-valkey-sessions.adb:75:74]
  ; CALL Add
  ; apply Add (procedure)
  %t82 = load i64, ptr %__frame.ends_s12669
  call void @sparrow__valkey__add_s2330552799(ptr %link_s12671, i64 %t82)
  ; [sparrow-valkey-sessions.adb:75:92]
  ; CALL Add
  ; apply Add (procedure)
  %t84 = getelementptr [2 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd9, 1
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %fat.86)
  ; [sparrow-valkey-sessions.adb:76:13]
  ; CALL Start
  ; apply Start (procedure)
  %t88 = getelementptr [8 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %t88, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr @.bnd10, 1
  call void @sparrow__valkey__start_s3122384204(ptr %link_s12671, {ptr, ptr} %fat.90)
  ; [sparrow-valkey-sessions.adb:76:39]
  ; CALL Add
  ; apply Add (procedure)
  ; apply User_Key (function)
  %t92 = load ptr, ptr %__frame.this__renamed_addr_s12667  ; renamed address
  %t93 = load {ptr, ptr}, ptr %__frame.user_s12664
  %t94 = call {ptr, ptr} @sparrow__valkey__sessions__user_key_s3334381628(ptr %t92, {ptr, ptr} %t93)
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %t94)
  ; [sparrow-valkey-sessions.adb:76:74]
  ; CALL Add
  ; apply Add (procedure)
  %t96 = load i64, ptr %__frame.ends_s12669
  call void @sparrow__valkey__add_s2330552799(ptr %link_s12671, i64 %t96)
  ; [sparrow-valkey-sessions.adb:76:92]
  ; CALL Add
  ; apply Add (procedure)
  %t98 = getelementptr [2 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.99 = insertvalue {ptr, ptr} undef, ptr %t98, 0
  %fat.100 = insertvalue {ptr, ptr} %fat.data.99, ptr @.bnd11, 1
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12671, {ptr, ptr} %fat.100)
  br label %L158
L162:
  br label %L158
  ; -- END IF
L158:
  ; [sparrow-valkey-sessions.adb:78:10]
  ; CALL Read_Replies
  ; apply Read_Replies (procedure)
  call void @sparrow__valkey__pools__read_replies_s3557550934(ptr %link_s12671)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Delete
  ; [sparrow-valkey-sessions.adb:84:4]
; ============================================================
define void @sparrow__valkey__sessions__delete_s2813789939(i64 %p0, {ptr, ptr} %p1) {
entry:
  %__frame_base = alloca i8, i64 72, align 16
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L164, label %L163, !prof !1  ; stack extent probe
L163:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L164
L164:
  ; Frame for nested function access
  %context_s12672 = getelementptr i8, ptr %__frame_base, i64 0
  store i64 %p0, ptr %context_s12672
  %id_s12673 = getelementptr i8, ptr %__frame_base, i64 8
  store {ptr, ptr} %p1, ptr %id_s12673
  %this__renamed_addr_s12674 = getelementptr i8, ptr %__frame_base, i64 24  ; renamed address slot in frame
  ; apply To_Table (function)
  %t5 = load i64, ptr %context_s12672
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L165, label %L166, !prof !0
L165:
  br label %L167
L167:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L166:
  store ptr %t7, ptr %this__renamed_addr_s12674
  store i1 true, ptr @action_s12676.elab  ; Action body elaborated
  ; [sparrow-valkey-sessions.adb:91:7]
  ; CALL With_Connection
  ; apply With_Connection (procedure)
  %t10 = load ptr, ptr %this__renamed_addr_s12674  ; renamed address
  %t11 = getelementptr i8, ptr %t10, i64 0  ; field
  %t12 = load ptr, ptr %t11  ; .Links
  %t13 = icmp eq ptr %t12, null
  br i1 %t13, label %L168, label %L169, !prof !0
L168:
  br label %L167  ; access check (null exclusion)
L169:
  %t14 = getelementptr i8, ptr @action_s12676, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %__frame_base, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L170, label %L171, !prof !0
L170:
  br label %L167  ; access check (null exclusion)
L171:
  call void @sparrow__valkey__pools__with_connection_s2525652881(ptr %t12, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; PROCEDURE Action (nested)
  ; [sparrow-valkey-sessions.adb:86:7]
; ============================================================
define void @action_s12676(ptr %__parent_frame, ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L173, label %L172, !prof !1  ; stack extent probe
L172:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L173
L173:
  %__frame.context_s12672 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.id_s12673 = getelementptr i8, ptr %__parent_frame, i64 8
  %__frame.this__renamed_addr_s12674 = getelementptr i8, ptr %__parent_frame, i64 24
  %__frame.this_s12675 = getelementptr i8, ptr %__parent_frame, i64 32
  %link_s12677 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey-sessions.adb:88:10]
  ; CALL Delete
  ; apply Delete (procedure)
  ; apply Session_Key (function)
  %t8 = load ptr, ptr %__frame.this__renamed_addr_s12674  ; renamed address
  %t9 = load {ptr, ptr}, ptr %__frame.id_s12673
  %t10 = call {ptr, ptr} @sparrow__valkey__sessions__session_key_s3334381628(ptr %t8, {ptr, ptr} %t9)
  call void @sparrow__valkey__delete_s3122384204(ptr %link_s12677, {ptr, ptr} %t10)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Delete_User
  ; [sparrow-valkey-sessions.adb:94:4]
; ============================================================
define void @sparrow__valkey__sessions__delete_user_s2813789939(i64 %p0, {ptr, ptr} %p1) {
entry:
  %__frame_base = alloca i8, i64 72, align 16
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L175, label %L174, !prof !1  ; stack extent probe
L174:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L175
L175:
  ; Frame for nested function access
  %context_s12678 = getelementptr i8, ptr %__frame_base, i64 0
  store i64 %p0, ptr %context_s12678
  %user_s12679 = getelementptr i8, ptr %__frame_base, i64 8
  store {ptr, ptr} %p1, ptr %user_s12679
  %this__renamed_addr_s12680 = getelementptr i8, ptr %__frame_base, i64 24  ; renamed address slot in frame
  ; apply To_Table (function)
  %t5 = load i64, ptr %context_s12678
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t8 = icmp eq ptr %t7, null
  br i1 %t8, label %L176, label %L177, !prof !0
L176:
  br label %L178
L178:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L177:
  store ptr %t7, ptr %this__renamed_addr_s12680
  store i1 true, ptr @action_s12682.elab  ; Action body elaborated
  ; [sparrow-valkey-sessions.adb:103:7]
  ; CALL With_Connection
  ; apply With_Connection (procedure)
  %t10 = load ptr, ptr %this__renamed_addr_s12680  ; renamed address
  %t11 = getelementptr i8, ptr %t10, i64 0  ; field
  %t12 = load ptr, ptr %t11  ; .Links
  %t13 = icmp eq ptr %t12, null
  br i1 %t13, label %L179, label %L180, !prof !0
L179:
  br label %L178  ; access check (null exclusion)
L180:
  %t14 = getelementptr i8, ptr @action_s12682, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %__frame_base, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t18 = icmp eq ptr %a.data, null
  br i1 %t18, label %L181, label %L182, !prof !0
L181:
  br label %L178  ; access check (null exclusion)
L182:
  call void @sparrow__valkey__pools__with_connection_s2525652881(ptr %t12, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; PROCEDURE Action (nested)
  ; [sparrow-valkey-sessions.adb:96:7]
; ============================================================
define void @action_s12682(ptr %__parent_frame, ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L184, label %L183, !prof !1  ; stack extent probe
L183:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L184
L184:
  %__frame.context_s12678 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.user_s12679 = getelementptr i8, ptr %__parent_frame, i64 8
  %__frame.this__renamed_addr_s12680 = getelementptr i8, ptr %__parent_frame, i64 24
  %__frame.this_s12681 = getelementptr i8, ptr %__parent_frame, i64 32
  %link_s12683 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey-sessions.adb:98:10]
  ; CALL Start
  ; apply Start (procedure)
  %t8 = getelementptr [4 x i8], ptr @.str12, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd12, 1
  call void @sparrow__valkey__start_s3122384204(ptr %link_s12683, {ptr, ptr} %fat)
  ; [sparrow-valkey-sessions.adb:98:32]
  ; CALL Add
  ; apply Add (procedure)
  %t12 = load {ptr, ptr}, ptr @sparrow__valkey__sessions__delete_user_script
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12683, {ptr, ptr} %t12)
  ; [sparrow-valkey-sessions.adb:98:64]
  ; CALL Add
  ; apply Add (procedure)
  %t14 = add i32 0, 1
  %t15 = sext i32 %t14 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %link_s12683, i64 %t15)
  ; [sparrow-valkey-sessions.adb:99:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply User_Key (function)
  %t17 = load ptr, ptr %__frame.this__renamed_addr_s12680  ; renamed address
  %t18 = load {ptr, ptr}, ptr %__frame.user_s12679
  %t19 = call {ptr, ptr} @sparrow__valkey__sessions__user_key_s3334381628(ptr %t17, {ptr, ptr} %t18)
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12683, {ptr, ptr} %t19)
  ; [sparrow-valkey-sessions.adb:99:45]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Session_Key (function)
  %t21 = load ptr, ptr %__frame.this__renamed_addr_s12680  ; renamed address
  %t22 = getelementptr [0 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.23 = insertvalue {ptr, ptr} undef, ptr %t22, 0
  %fat.24 = insertvalue {ptr, ptr} %fat.data.23, ptr @.bnd13, 1
  %t25 = call {ptr, ptr} @sparrow__valkey__sessions__session_key_s3334381628(ptr %t21, {ptr, ptr} %fat.24)
  call void @sparrow__valkey__add_s3122384204(ptr %link_s12683, {ptr, ptr} %t25)
  ; [sparrow-valkey-sessions.adb:100:10]
  ; CALL Read_Replies
  ; apply Read_Replies (procedure)
  call void @sparrow__valkey__pools__read_replies_s3557550934(ptr %link_s12683)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__valkey__sessions___elab() {
entry:
  ; elaborate Delete_User_Script
  %t5 = getelementptr [44 x i8], ptr @.str14, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd14, 1
  %t8 = getelementptr [65 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd15, 1
  %t11 = getelementptr [38 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd16, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.20 = extractvalue {ptr, ptr} %fat.10, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %a.data.25 = extractvalue {ptr, ptr} %fat.10, 0
  %a.bounds.26 = extractvalue {ptr, ptr} %fat.13, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data.31 = extractvalue {ptr, ptr} %fat.13, 0
  %t32 = sext i32 %a1.first to i64
  %t33 = sext i32 %a1.last to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = sext i32 %a1.first.22 to i64
  %t39 = sext i32 %a1.last.24 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = add i64 %t37, %t43
  %t45 = sext i32 %a1.first.28 to i64
  %t46 = sext i32 %a1.last.30 to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = add i64 %t44, %t50
  %t52 = icmp eq i64 %t37, 0
  %t53 = select i1 %t52, i32 %a1.first.22, i32 %a1.first  ; result low (null-left → right's low)
  %t54 = icmp eq i64 %t44, 0
  %t55 = select i1 %t54, i32 %a1.first.28, i32 %t53  ; result low (null-left → right's low)
  %t56 = sext i32 %t55 to i64
  %t57 = add i64 %t56, %t51
  %t58 = sub i64 %t57, 1  ; low + total_len - 1
  %t59 = sext i32 %a1.last.30 to i64
  %t60 = select i1 %t54, i64 %t59, i64 %t58  ; result high (null-left → right's high)
  %t61 = icmp ne i64 %t51, 0
  %t63 = sext i32 2147483647 to i64
  %t64 = icmp sgt i64 %t60, %t63
  %t65 = and i1 %t64, %t61  ; upper-bound check (non-null result)
  br i1 %t65, label %L187, label %L188, !prof !0
L187:
  br label %L189
L189:
  %t66 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t66)  ; catenation result upper bound exceeds index subtype
  unreachable
L188:
  %a.block.bytes = add i64 %t51, 8  ; bounds and elements together
  %a.bounds.68 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.69 = getelementptr i8, ptr %a.bounds.68, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.69, ptr %a.data, i64 %t37, i1 false)
  %t70 = getelementptr i8, ptr %a.data.69, i64 %t37
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.25, i64 %t43, i1 false)
  %t71 = add i64 %t37, %t43  ; past operand 2
  %t72 = getelementptr i8, ptr %a.data.69, i64 %t71
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %a.data.31, i64 %t50, i1 false)
  %t73 = trunc i64 %t60 to i32
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  store i32 %t55, ptr %a1.first.addr.74
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  store i32 %t73, ptr %a1.last.addr.75
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %a.data.69, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr %a.bounds.68, 1
  %a.bounds.78 = extractvalue {ptr, ptr} %fat.77, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = sext i32 %a1.first.84 to i64
  %t88 = sext i32 %a1.last.86 to i64
  %t89 = sub i64 %t88, %t87
  %t90 = add i64 %t89, 1
  %t91 = icmp sgt i64 %t87, %t88
  %t92 = select i1 %t91, i64 0, i64 %t90
  %t93 = call ptr @__ada_allocate (i64 %t92)
  %a.data.94 = extractvalue {ptr, ptr} %fat.77, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t93, ptr %a.data.94, i64 %t92, i1 false)
  %t95 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %t95, i32 0
  store i32 %a1.first.80, ptr %a1.first.addr.96
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %t95, i32 1
  store i32 %a1.last.82, ptr %a1.last.addr.97
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %t93, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr %t95, 1
  store {ptr, ptr} %fat.99, ptr @sparrow__valkey__sessions__delete_user_script
  ; controlled Ptr_Valkey_Table__COLLECTION
  store i1 true, ptr @sparrow__valkey__sessions__table_s3537605759.elab  ; Table body elaborated
  store i1 true, ptr @sparrow__valkey__sessions__read_s3009750785.elab  ; Read body elaborated
  store i1 true, ptr @sparrow__valkey__sessions__write_s3295467566.elab  ; Write body elaborated
  store i1 true, ptr @sparrow__valkey__sessions__delete_s2813789939.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__valkey__sessions__delete_user_s2813789939.elab  ; Delete_User body elaborated
  store i1 true, ptr @sparrow__valkey__sessions.elab  ; Sessions body elaborated
  ret void
}


define void @sparrow__valkey__sessions___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L190
L192:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L191
L190:
  br label %L194
L194:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L195 [ i32 1, label %L196 ]
L196:
  store i32 0, ptr %t1
  br label %L197
L197:
  %t8 = call ptr @__ada_chain_detach (ptr @sparrow__valkey__sessions__ptr_valkey_table__collection)
  %t9 = icmp ne ptr %t8, null
  br i1 %t9, label %L198, label %L199
L198:
  %t10 = getelementptr i8, ptr %t8, i64 16
  invoke void @sparrow__valkey__sessions__valkey_table.finalize(ptr %t10)
          to label %L200 unwind label %L193
L200:
  br label %L197
L199:
  br label %L194
L193:
  %t11 = landingpad { ptr, i32 }
          cleanup
  br label %L192
L191:
  store i8 1, ptr @__finalize_failed
  br label %L194
L195:
  %t12 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L201, label %L202, !prof !0
L201:
  br label %L203
L203:
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; a Finalize propagated an exception
  unreachable
L202:
  ret void
}

; String constants
@sparrow__valkey__sessions.elab = linkonce_odr global i1 false
@sparrow__valkey__sessions__table_s3537605759.elab = linkonce_odr global i1 false
@sparrow__valkey__sessions__read_s3009750785.elab = linkonce_odr global i1 false
@sparrow__valkey__sessions__write_s3295467566.elab = linkonce_odr global i1 false
@sparrow__valkey__sessions__delete_s2813789939.elab = linkonce_odr global i1 false
@sparrow__valkey__sessions__delete_user_s2813789939.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__valkey__sessions__ptr_valkey_table = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__valkey__sessions__ptr_valkey_table
@__ada_pool.sparrow__stores__session_table_access = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__stores__session_table_access
@sparrow__valkey__sessions__session_key_s3334381628.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [8 x i8] c"session:", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@sparrow__valkey__sessions__user_key_s3334381628.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [5 x i8] c"user:", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@action_s12660.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@action_s12670.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [3 x i8] c"SET", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [4 x i8] c"EXAT", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [4 x i8] c"SADD", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [8 x i8] c"EXPIREAT", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [2 x i8] c"NX", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [8 x i8] c"EXPIREAT", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [2 x i8] c"GT", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@action_s12676.elab = linkonce_odr global i1 false
@action_s12682.elab = linkonce_odr global i1 false
@.str12 = private unnamed_addr constant [4 x i8] c"EVAL", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [44 x i8] c"local ids = redis.call('SMEMBERS', KEYS[1]) ", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 44]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [65 x i8] c"for _, id in ipairs(ids) do redis.call('DEL', ARGV[1] .. id) end ", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 65]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [38 x i8] c"redis.call('DEL', KEYS[1]) return #ids", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 38]  ; static bounds for 1 dims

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

  ; [sparrow.ads:54:3]
  ; CONST Version : {ptr, ptr}

; ============================================================
; FUNCTION Truncation
  ; [sparrow.adb:10:3]
; ============================================================
; FUNCTION Floor
  ; [sparrow.adb:24:3]
; ============================================================
; FUNCTION Ceiling
  ; [sparrow.adb:34:3]
; Package body elaboration
define linkonce_odr void @sparrow___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__truncation_s2973613743.elab  ; Truncation body elaborated
  store i1 true, ptr @sparrow__floor_s2973613743.elab  ; Floor body elaborated
  store i1 true, ptr @sparrow__ceiling_s2973613743.elab  ; Ceiling body elaborated
  store i1 true, ptr @sparrow.elab  ; Sparrow body elaborated
  ret void
}


; String constants
@sparrow.elab = linkonce_odr global i1 false
@sparrow__floor_s2973613743.elab = linkonce_odr global i1 false
@sparrow__ceiling_s2973613743.elab = linkonce_odr global i1 false
@sparrow__truncation_s2973613743.elab = linkonce_odr global i1 false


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
  br i1 %stack.fits, label %L779, label %L778, !prof !1  ; stack extent probe
L778:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L779
L779:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L781, label %L780, !prof !1
L780:
  br label %L782
L782:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L781:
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
; External Ada subprogram declarations

  ; [sparrow-valkey_protocol.ads:11:4]
  ; CONST Max_Elements : i32
  ; [sparrow-valkey_protocol.ads:12:4]
  ; CONST Max_Bulk_Length : i32
  ; [sparrow-valkey_protocol.adb:5:4]
  ; CONST CRLF : {ptr, ptr}
@sparrow__valkey_protocol__crlf.data = linkonce_odr global [2 x i8] zeroinitializer
@sparrow__valkey_protocol__crlf.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 2 }
@sparrow__valkey_protocol__crlf = linkonce_odr constant {ptr, ptr} { ptr @sparrow__valkey_protocol__crlf.data, ptr @sparrow__valkey_protocol__crlf.bounds }

; ============================================================
; FUNCTION Line_End
  ; [sparrow-valkey_protocol.adb:8:4]
; ============================================================
define linkonce_odr i32 @sparrow__valkey_protocol__line_end_s2920819091({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s12140 = alloca {ptr, ptr}
  %from_s12141 = alloca i32
  %index_s12142 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %data_s12140
  store i32 %p1, ptr %from_s12141
  ; [sparrow-valkey_protocol.adb:10:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %from_s12141
  %t7 = load {ptr, ptr}, ptr %data_s12140
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t11 = icmp sgt i32 %t5, %a1.last
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L786, label %L787  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L786:
  ; [sparrow-valkey_protocol.adb:11:10]
  ; RETURN from Line_End
  %t14 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t14
L787:
  br label %L785
  ; -- END IF
L785:
  ; [sparrow-valkey_protocol.adb:13:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t15 = load i32, ptr %from_s12141
  %t17 = load {ptr, ptr}, ptr %data_s12140
  %a.bounds.18 = extractvalue {ptr, ptr} %t17, 1
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.20, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L788, label %L789, !prof !0
L788:
  br label %L790
L790:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L789:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t15, %t24
  br i1 %Index.range.null, label %L794, label %L791, !prof !5  ; -> loop.exit / loop.init
L791:
  store i32 %t15, ptr %index_s12142
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L792
L792:
  %t29 = load i32, ptr %index_s12142
  ; [sparrow-valkey_protocol.adb:14:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t30 = load {ptr, ptr}, ptr %data_s12140
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = load i32, ptr %index_s12142
  %a.last = sext i32 %t37 to i64
  %t39 = sext i32 %a1.first to i64
  %t40 = sext i32 %a1.last.36 to i64
  %index.offset = sub i64 %a.last, %t39  ; index - first
  %t42 = sub i64 %t40, %t39
  %t43 = add i64 %t42, 1
  %t44 = icmp slt i64 %t43, 1
  %index.room = select i1 %t44, i64 0, i64 %t43  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L796, label %L797, !prof !0
L796:
  br label %L790  ; index check failed
L797:
  %t47 = sext i32 %t37 to i64
  %t48 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t47, %t48  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t53 = icmp eq i8 %a.elt, 13
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br label %Landthen_check800
Landthen_check800:
  br i1 %t55, label %Landthen_right798, label %Landthen_done799
Landthen_right798:
  ; apply Data (symbol)
  %t56 = load {ptr, ptr}, ptr %data_s12140
  %a.data.57 = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = load i32, ptr %index_s12142
  %t64 = add i32 0, 1
  %t66 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t63, i32 %t64)
  %t67 = extractvalue {i32, i1} %t66, 0
  %t68 = extractvalue {i32, i1} %t66, 1
  br i1 %t68, label %L801, label %L802, !prof !0
L801:
  br label %L790  ; arithmetic overflow
L802:
  %a.last.69 = sext i32 %t67 to i64
  %t70 = sext i32 %a1.first.60 to i64
  %t71 = sext i32 %a1.last.62 to i64
  %index.offset.72 = sub i64 %a.last.69, %t70  ; index - first
  %t73 = sub i64 %t71, %t70
  %t74 = add i64 %t73, 1
  %t75 = icmp slt i64 %t74, 1
  %index.room.76 = select i1 %t75, i64 0, i64 %t74  ; the elements
  %index.outside.77 = icmp uge i64 %index.offset.72, %index.room.76
  br i1 %index.outside.77, label %L803, label %L804, !prof !0
L803:
  br label %L790  ; index check failed
L804:
  %t78 = sext i32 %t67 to i64
  %t79 = sext i32 %a1.first.60 to i64
  %elt.offset.80 = sub nsw i64 %t78, %t79  ; index - A'FIRST
  %a.elt.addr.81 = getelementptr inbounds i8, ptr %a.data.57, i64 %elt.offset.80  ; &A (I)
  %a.elt.82 = load i8, ptr %a.elt.addr.81  ; A (I)
  %t84 = icmp eq i8 %a.elt.82, 10
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_merge805
Landthen_merge805:
  br label %Landthen_done799
Landthen_done799:
  %t87 = phi i1 [ false, %Landthen_check800 ], [ %t86, %Landthen_merge805 ]
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L806, label %L807  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L806:
  ; [sparrow-valkey_protocol.adb:15:13]
  ; RETURN from Line_End
  %t90 = load i32, ptr %index_s12142
  ret i32 %t90
L807:
  br label %L795
  ; -- END IF
L795:
  br label %L793
L793:
  %Index.at.last = icmp eq i32 %t29, %t24
  br i1 %Index.at.last, label %L794, label %L808  ; -> loop.exit / loop.inc
L808:
  %t92 = add nsw i32 %t29, 1
  store i32 %t92, ptr %index_s12142
  br label %L792
L794:
  ; [sparrow-valkey_protocol.adb:18:7]
  ; RETURN from Line_End
  %t93 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t93
}


; ============================================================
; FUNCTION Number_Of
  ; [sparrow-valkey_protocol.adb:29:4]
; ============================================================
define linkonce_odr ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %p0) {
entry:
  %text_s12146 = alloca {ptr, ptr}
  %negative_s12147 = alloca i8, align 4
  %first_s12148 = alloca i32
  %value_s12149 = alloca i64
  %index_s12150 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s12146
  ; [sparrow-valkey_protocol.adb:31:7]
  ; CONST Negative : i8
  %t6 = load {ptr, ptr}, ptr %text_s12146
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
  br label %Landthen_check813
Landthen_check813:
  br i1 %t22, label %Landthen_right811, label %Landthen_done812
Landthen_right811:
  ; apply Text (symbol)
  %t23 = load {ptr, ptr}, ptr %text_s12146
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a.last = sext i32 %a1.first.34 to i64
  %t36 = sext i32 %a1.first.27 to i64
  %t37 = sext i32 %a1.last.29 to i64
  %index.offset = sub i64 %a.last, %t36  ; index - first
  %t39 = sub i64 %t37, %t36
  %t40 = add i64 %t39, 1
  %t41 = icmp slt i64 %t40, 1
  %index.room = select i1 %t41, i64 0, i64 %t40  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L814, label %L815, !prof !0
L814:
  br label %L816
L816:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; index check failed
  unreachable
L815:
  %t45 = sext i32 %a1.first.34 to i64
  %t46 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t45, %t46  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t50 = add i8 0, 45
  %t51 = icmp eq i8 %a.elt, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge817
Landthen_merge817:
  br label %Landthen_done812
Landthen_done812:
  %t54 = phi i1 [ false, %Landthen_check813 ], [ %t53, %Landthen_merge817 ]
  %t55 = zext i1 %t54 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t55, ptr %negative_s12147
  ; [sparrow-valkey_protocol.adb:32:7]
  ; CONST First : i32
  ; [sparrow-valkey_protocol.adb:32:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t56 = load i8, ptr %negative_s12147
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L819, label %L820  ; IF expression condition
L819:
  %t59 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.60 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %t63 = add i32 0, 1
  %t65 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.62, i32 %t63)
  %t66 = extractvalue {i32, i1} %t65, 0
  %t67 = extractvalue {i32, i1} %t65, 1
  br i1 %t67, label %L821, label %L822, !prof !0
L821:
  br label %L816  ; arithmetic overflow
L822:
  br label %L823
L823:
  br label %L818
L820:
  %t69 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  br label %L824
L824:
  br label %L818
L818:
  %t73 = phi i32 [ %t66, %L823 ], [ %a1.first.72, %L824 ]
  store i32 %t73, ptr %first_s12148
  ; [sparrow-valkey_protocol.adb:33:7]
  ; VAR Value : i64
  %t74 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t75 = sext i32 %t74 to i64
  store i64 %t75, ptr %value_s12149
  ; [sparrow-valkey_protocol.adb:35:7]
  ; IF statement
  ; -- evaluate condition
  %t77 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.78 = extractvalue {ptr, ptr} %t77, 1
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
  %t89 = add i32 0, 0
  %t91 = sext i32 %t89 to i64
  %t90 = icmp eq i64 %t88, %t91
  %t92 = zext i1 %t90 to i8
  %t93 = icmp ne i8 %t92, 0
  br label %Lorelse_check828
Lorelse_check828:
  br i1 %t93, label %Lorelse_done827, label %Lorelse_right826
Lorelse_right826:
  %t94 = load i32, ptr %first_s12148
  %t96 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.97 = extractvalue {ptr, ptr} %t96, 1
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = icmp sgt i32 %t94, %a1.last.99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Lorelse_merge829
Lorelse_merge829:
  br label %Lorelse_done827
Lorelse_done827:
  %t103 = phi i1 [ true, %Lorelse_check828 ], [ %t102, %Lorelse_merge829 ]
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_check832
Lorelse_check832:
  br i1 %t105, label %Lorelse_done831, label %Lorelse_right830
Lorelse_right830:
  %t107 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.108 = extractvalue {ptr, ptr} %t107, 1
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %t111 = load i32, ptr %first_s12148
  %t113 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.110, i32 %t111)
  %t114 = extractvalue {i32, i1} %t113, 0
  %t115 = extractvalue {i32, i1} %t113, 1
  br i1 %t115, label %L833, label %L834, !prof !0
L833:
  br label %L816  ; arithmetic overflow
L834:
  %t116 = add i32 0, 1
  %t118 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t114, i32 %t116)
  %t119 = extractvalue {i32, i1} %t118, 0
  %t120 = extractvalue {i32, i1} %t118, 1
  br i1 %t120, label %L835, label %L836, !prof !0
L835:
  br label %L816  ; arithmetic overflow
L836:
  %t121 = add i32 0, 18
  %t122 = icmp sgt i32 %t119, %t121
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br label %Lorelse_merge837
Lorelse_merge837:
  br label %Lorelse_done831
Lorelse_done831:
  %t125 = phi i1 [ true, %Lorelse_check832 ], [ %t124, %Lorelse_merge837 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L838, label %L839  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L838:
  ; [sparrow-valkey_protocol.adb:36:10]
  ; RETURN from Number_Of
  %t128 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t129 = getelementptr i8, ptr %t128, i64 0  ; field
  store i8 0, ptr %t129
  ret ptr %t128
L839:
  br label %L825
  ; -- END IF
L825:
  ; [sparrow-valkey_protocol.adb:38:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t131 = load i32, ptr %first_s12148
  %t133 = load {ptr, ptr}, ptr %text_s12146
  %a.bounds.134 = extractvalue {ptr, ptr} %t133, 1
  %a1.last.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.136 = load i32, ptr %a1.last.addr.135
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t131, %a1.last.136
  br i1 %Index.range.null, label %L843, label %L840, !prof !5  ; -> loop.exit / loop.init
L840:
  store i32 %t131, ptr %index_s12150
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L841
L841:
  %t139 = load i32, ptr %index_s12150
  ; [sparrow-valkey_protocol.adb:39:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t140 = load {ptr, ptr}, ptr %text_s12146
  %a.data.141 = extractvalue {ptr, ptr} %t140, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = load i32, ptr %index_s12150
  %a.last.148 = sext i32 %t147 to i64
  %t149 = sext i32 %a1.first.144 to i64
  %t150 = sext i32 %a1.last.146 to i64
  %index.offset.151 = sub i64 %a.last.148, %t149  ; index - first
  %t152 = sub i64 %t150, %t149
  %t153 = add i64 %t152, 1
  %t154 = icmp slt i64 %t153, 1
  %index.room.155 = select i1 %t154, i64 0, i64 %t153  ; the elements
  %index.outside.156 = icmp uge i64 %index.offset.151, %index.room.155
  br i1 %index.outside.156, label %L845, label %L846, !prof !0
L845:
  br label %L816  ; index check failed
L846:
  %t157 = sext i32 %t147 to i64
  %t158 = sext i32 %a1.first.144 to i64
  %elt.offset.159 = sub nsw i64 %t157, %t158  ; index - A'FIRST
  %a.elt.addr.160 = getelementptr inbounds i8, ptr %a.data.141, i64 %elt.offset.159  ; &A (I)
  %a.elt.161 = load i8, ptr %a.elt.addr.160  ; A (I)
  %t162 = add i8 0, 48
  %t163 = add i8 0, 57
  %t164 = zext i8 %a.elt.161 to i32
  %t165 = zext i8 %t162 to i32
  %t166 = zext i8 %t163 to i32
  %t167 = icmp sge i32 %t164, %t165
  %t168 = icmp sle i32 %t164, %t166
  %t169 = and i1 %t167, %t168
  %t170 = xor i1 %t169, 1
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br label %Lorelse_check849
Lorelse_check849:
  br i1 %t172, label %Lorelse_done848, label %Lorelse_right847
Lorelse_right847:
  %t173 = load i64, ptr %value_s12149
  %t174 = add i64 0, 9223372036854775807  ; Last'LAST
  %t175 = add i32 0, 9
  %t177 = sext i32 %t175 to i64
  %t178 = sub nsw i64 %t174, %t177  ; wrapping here is erroneous or impossible
  %t179 = add i32 0, 10
  %t181 = sext i32 %t179 to i64
  %t180 = udiv i64 %t178, %t181
  %t182 = icmp sgt i64 %t173, %t180
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br label %Lorelse_merge850
Lorelse_merge850:
  br label %Lorelse_done848
Lorelse_done848:
  %t185 = phi i1 [ true, %Lorelse_check849 ], [ %t184, %Lorelse_merge850 ]
  %t186 = zext i1 %t185 to i8
  %t187 = icmp ne i8 %t186, 0
  br i1 %t187, label %L851, label %L852  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L851:
  ; [sparrow-valkey_protocol.adb:40:13]
  ; RETURN from Number_Of
  %t188 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t189 = getelementptr i8, ptr %t188, i64 0  ; field
  store i8 0, ptr %t189
  ret ptr %t188
L852:
  br label %L844
  ; -- END IF
L844:
  ; [sparrow-valkey_protocol.adb:42:10]
  ; ASSIGN Value :=
  %t191 = load i64, ptr %value_s12149
  %t192 = add i32 0, 10
  %t194 = sext i32 %t192 to i64
  %t195 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t191, i64 %t194)
  %t196 = extractvalue {i64, i1} %t195, 0
  %t197 = extractvalue {i64, i1} %t195, 1
  br i1 %t197, label %L853, label %L854, !prof !0
L853:
  br label %L816  ; arithmetic overflow
L854:
  ; apply Long (type conversion)
  ; apply Text (symbol)
  %t199 = load {ptr, ptr}, ptr %text_s12146
  %a.data.200 = extractvalue {ptr, ptr} %t199, 0
  %a.bounds.201 = extractvalue {ptr, ptr} %t199, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %t206 = load i32, ptr %index_s12150
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.203 to i64
  %t209 = sext i32 %a1.last.205 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L855, label %L856, !prof !0
L855:
  br label %L816  ; index check failed
L856:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.203 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds i8, ptr %a.data.200, i64 %elt.offset.218  ; &A (I)
  %a.elt.220 = load i8, ptr %a.elt.addr.219  ; A (I)
  %t221 = zext i8 %a.elt.220 to i32
  %t223 = add i8 0, 48
  %t224 = zext i8 %t223 to i32
  %t226 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t221, i32 %t224)
  %t227 = extractvalue {i32, i1} %t226, 0
  %t228 = extractvalue {i32, i1} %t226, 1
  br i1 %t228, label %L857, label %L858, !prof !0
L857:
  br label %L816  ; arithmetic overflow
L858:
  %t229 = sext i32 %t227 to i64
  %t231 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t196, i64 %t229)
  %t232 = extractvalue {i64, i1} %t231, 0
  %t233 = extractvalue {i64, i1} %t231, 1
  br i1 %t233, label %L859, label %L860, !prof !0
L859:
  br label %L816  ; arithmetic overflow
L860:
  store i64 %t232, ptr %value_s12149  ; assignment
  br label %L842
L842:
  %Index.at.last = icmp eq i32 %t139, %a1.last.136
  br i1 %Index.at.last, label %L843, label %L861  ; -> loop.exit / loop.inc
L861:
  %t236 = add nsw i32 %t139, 1
  store i32 %t236, ptr %index_s12150
  br label %L841
L843:
  ; [sparrow-valkey_protocol.adb:44:7]
  ; RETURN from Number_Of
  %t237 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t238 = getelementptr i8, ptr %t237, i64 0  ; field
  store i8 1, ptr %t238
  %t240 = getelementptr i8, ptr %t237, i64 1  ; field
  ; [sparrow-valkey_protocol.adb:44:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t241 = load i8, ptr %negative_s12147
  %t242 = icmp ne i8 %t241, 0
  br i1 %t242, label %L863, label %L864  ; IF expression condition
L863:
  %t243 = load i64, ptr %value_s12149
  %t246 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t243)
  %t247 = extractvalue {i64, i1} %t246, 0
  %t248 = extractvalue {i64, i1} %t246, 1
  br i1 %t248, label %L865, label %L866, !prof !0
L865:
  br label %L816  ; arithmetic overflow
L866:
  br label %L867
L867:
  br label %L862
L864:
  %t249 = load i64, ptr %value_s12149
  br label %L868
L868:
  br label %L862
L862:
  %t250 = phi i64 [ %t247, %L867 ], [ %t249, %L868 ]
  store i64 %t250, ptr %t240
  ret ptr %t237
}


; ============================================================
; FUNCTION Element_At
  ; [sparrow-valkey_protocol.adb:47:4]
; ============================================================
define linkonce_odr i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s12151 = alloca {ptr, ptr}
  %position_s12152 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %malformed_element_s12153 = alloca [21 x i8], align 8  ; record type
  %incomplete_element_s12154 = alloca [21 x i8], align 8  ; record type
  %last_line_s12155 = alloca i32
  %t103 = alloca i1  ; membership choices
  %ss.mark.149 = alloca { ptr, i64, i64 }
  %line_s12156 = alloca [8 x i8], align 8  ; record type
  %next_s12157 = alloca i32
  %t199 = alloca [21 x i8]  ; record aggregate
  %t210 = alloca [21 x i8]  ; record aggregate
  %ss.mark.221 = alloca { ptr, i64, i64 }
  %value_s12158 = alloca [9 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t271 = alloca [21 x i8]  ; record aggregate
  %ss.mark.288 = alloca { ptr, i64, i64 }
  %count_s12159 = alloca [9 x i8], align 8  ; record type
  %a.bounds.slot.321 = alloca [2 x i32]  ; bounds for 1 dims
  %t371 = alloca [21 x i8]  ; record aggregate
  %t423 = alloca [21 x i8]  ; record aggregate
  %text_last_s12160 = alloca i32
  %a.bounds.slot.552 = alloca [2 x i32]  ; bounds for 1 dims
  %t586 = alloca i1  ; whether the elements agree
  %t597 = alloca [21 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %data_s12151
  store i32 %p1, ptr %position_s12152
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey_protocol.adb:48:7]
  ; CONST Malformed_Element : ptr
  %t8 = getelementptr i8, ptr %malformed_element_s12153, i64 0  ; field
  store i8 7, ptr %t8
  %t10 = getelementptr i8, ptr %malformed_element_s12153, i64 1  ; Text
  %t11 = add i32 0, 1
  %t14 = icmp sge i32 %t11, 1
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L872, label %L871, !prof !1
L871:
  br label %L873
L873:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L872:
  %t18 = getelementptr i8, ptr %t10, i64 0  ; First default
  store i32 %t11, ptr %t18
  %t19 = add i32 0, 0
  %t22 = icmp sge i32 %t19, 0
  %t23 = icmp sle i32 %t19, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L875, label %L874, !prof !1
L874:
  br label %L873  ; bound check
L875:
  %t25 = getelementptr i8, ptr %t10, i64 4  ; Last default
  store i32 %t19, ptr %t25
  %t26 = getelementptr i8, ptr %malformed_element_s12153, i64 9  ; field
  %t27 = add i64 0, 0
  store i64 %t27, ptr %t26
  %t28 = getelementptr i8, ptr %malformed_element_s12153, i64 17  ; field
  %t29 = add i32 0, 1
  %t32 = icmp sge i32 %t29, 1
  %t33 = icmp sle i32 %t29, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L877, label %L876, !prof !1
L876:
  br label %L873  ; bound check
L877:
  store i32 %t29, ptr %t28
  ; [sparrow-valkey_protocol.adb:49:7]
  ; CONST Incomplete_Element : ptr
  %t36 = getelementptr i8, ptr %incomplete_element_s12154, i64 0  ; field
  store i8 6, ptr %t36
  %t38 = getelementptr i8, ptr %incomplete_element_s12154, i64 1  ; Text
  %t39 = add i32 0, 1
  %t42 = icmp sge i32 %t39, 1
  %t43 = icmp sle i32 %t39, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L879, label %L878, !prof !1
L878:
  br label %L873  ; bound check
L879:
  %t45 = getelementptr i8, ptr %t38, i64 0  ; First default
  store i32 %t39, ptr %t45
  %t46 = add i32 0, 0
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L881, label %L880, !prof !1
L880:
  br label %L873  ; bound check
L881:
  %t52 = getelementptr i8, ptr %t38, i64 4  ; Last default
  store i32 %t46, ptr %t52
  %t53 = getelementptr i8, ptr %incomplete_element_s12154, i64 9  ; field
  %t54 = add i64 0, 0
  store i64 %t54, ptr %t53
  %t55 = getelementptr i8, ptr %incomplete_element_s12154, i64 17  ; field
  %t56 = add i32 0, 1
  %t59 = icmp sge i32 %t56, 1
  %t60 = icmp sle i32 %t56, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L883, label %L882, !prof !1
L882:
  br label %L873  ; bound check
L883:
  store i32 %t56, ptr %t55
  ; [sparrow-valkey_protocol.adb:50:7]
  ; CONST Last_Line : i32
  ; [sparrow-valkey_protocol.adb:50:49]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t62 = load i32, ptr %position_s12152
  %t64 = load {ptr, ptr}, ptr %data_s12151
  %a.bounds = extractvalue {ptr, ptr} %t64, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t68 = icmp slt i32 %t62, %a1.last
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L885, label %L886  ; IF expression condition
L885:
  ; apply Line_End (function)
  %t71 = load {ptr, ptr}, ptr %data_s12151
  %t72 = load i32, ptr %position_s12152
  %t73 = add i32 0, 1
  %t75 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t72, i32 %t73)
  %t76 = extractvalue {i32, i1} %t75, 0
  %t77 = extractvalue {i32, i1} %t75, 1
  br i1 %t77, label %L887, label %L888, !prof !0
L887:
  br label %L873  ; arithmetic overflow
L888:
  %t78 = call i32 @sparrow__valkey_protocol__line_end_s2920819091({ptr, ptr} %t71, i32 %t76)
  br label %L889
L889:
  br label %L884
L886:
  %t79 = add i32 0, 0
  br label %L890
L890:
  br label %L884
L884:
  %t80 = phi i32 [ %t78, %L889 ], [ %t79, %L890 ]
  store i32 %t80, ptr %last_line_s12155
  ; [sparrow-valkey_protocol.adb:52:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t81 = load {ptr, ptr}, ptr %data_s12151
  %a.data = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = load i32, ptr %position_s12152
  %a.last = sext i32 %t88 to i64
  %t90 = sext i32 %a1.first to i64
  %t91 = sext i32 %a1.last.87 to i64
  %index.offset = sub i64 %a.last, %t90  ; index - first
  %t93 = sub i64 %t91, %t90
  %t94 = add i64 %t93, 1
  %t95 = icmp slt i64 %t94, 1
  %index.room = select i1 %t95, i64 0, i64 %t94  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L892, label %L893, !prof !0
L892:
  br label %L873  ; index check failed
L893:
  %t98 = sext i32 %t88 to i64
  %t99 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t98, %t99  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t103
  %t104 = add i8 0, 43
  %t105 = icmp eq i8 %a.elt, %t104
  %t106 = xor i1 %t105, 1
  %t107 = load i1, ptr %t103
  %t108 = and i1 %t107, %t106
  store i1 %t108, ptr %t103
  %t109 = load i1, ptr %t103
  br i1 %t109, label %L895, label %L894  ; try the next choice while none has matched
L895:
  %t110 = add i8 0, 45
  %t111 = icmp eq i8 %a.elt, %t110
  %t112 = xor i1 %t111, 1
  %t113 = load i1, ptr %t103
  %t114 = and i1 %t113, %t112
  store i1 %t114, ptr %t103
  %t115 = load i1, ptr %t103
  br i1 %t115, label %L896, label %L894  ; try the next choice while none has matched
L896:
  %t116 = add i8 0, 58
  %t117 = icmp eq i8 %a.elt, %t116
  %t118 = xor i1 %t117, 1
  %t119 = load i1, ptr %t103
  %t120 = and i1 %t119, %t118
  store i1 %t120, ptr %t103
  %t121 = load i1, ptr %t103
  br i1 %t121, label %L897, label %L894  ; try the next choice while none has matched
L897:
  %t122 = add i8 0, 36
  %t123 = icmp eq i8 %a.elt, %t122
  %t124 = xor i1 %t123, 1
  %t125 = load i1, ptr %t103
  %t126 = and i1 %t125, %t124
  store i1 %t126, ptr %t103
  %t127 = load i1, ptr %t103
  br i1 %t127, label %L898, label %L894  ; try the next choice while none has matched
L898:
  %t128 = add i8 0, 42
  %t129 = icmp eq i8 %a.elt, %t128
  %t130 = xor i1 %t129, 1
  %t131 = load i1, ptr %t103
  %t132 = and i1 %t131, %t130
  store i1 %t132, ptr %t103
  br label %L894
L894:
  %t133 = load i1, ptr %t103
  %t134 = xor i1 %t133, 1
  %t135 = xor i1 %t134, 1
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br i1 %t137, label %L899, label %L900  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L899:
  ; [sparrow-valkey_protocol.adb:53:10]
  ; RETURN from Element_At
  %t139 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i168 %t139

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:54:7]
L900:
  %t141 = load i32, ptr %last_line_s12155
  %t142 = add i32 0, 0
  %t143 = icmp eq i32 %t141, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br i1 %t145, label %L901, label %L902  ; ELSIF cond
L901:
  ; [sparrow-valkey_protocol.adb:55:10]
  ; RETURN from Element_At
  %t147 = load i168, ptr %incomplete_element_s12154, align 1  ; the result travels in registers
  %ss.mark.held.148 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.148)  ; leaving every secondary stack master
  ret i168 %t147
L902:
  br label %L891
  ; -- END IF
L891:
  ; [sparrow-valkey_protocol.adb:58:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.150 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.150, ptr %ss.mark.149
  ; [sparrow-valkey_protocol.adb:59:10]
  ; CONST Line : ptr
  %t152 = getelementptr i8, ptr %line_s12156, i64 0  ; field
  %t153 = load i32, ptr %position_s12152
  %t154 = add i32 0, 1
  %t156 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t153, i32 %t154)
  %t157 = extractvalue {i32, i1} %t156, 0
  %t158 = extractvalue {i32, i1} %t156, 1
  br i1 %t158, label %L903, label %L904, !prof !0
L903:
  br label %L873  ; arithmetic overflow
L904:
  store i32 %t157, ptr %t152
  %t159 = getelementptr i8, ptr %line_s12156, i64 4  ; field
  %t160 = load i32, ptr %last_line_s12155
  %t161 = add i32 0, 1
  %t163 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t160, i32 %t161)
  %t164 = extractvalue {i32, i1} %t163, 0
  %t165 = extractvalue {i32, i1} %t163, 1
  br i1 %t165, label %L905, label %L906, !prof !0
L905:
  br label %L873  ; arithmetic overflow
L906:
  store i32 %t164, ptr %t159
  ; [sparrow-valkey_protocol.adb:60:10]
  ; CONST Next : i32
  %t166 = load i32, ptr %last_line_s12155
  %t167 = add i32 0, 2
  %t169 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t166, i32 %t167)
  %t170 = extractvalue {i32, i1} %t169, 0
  %t171 = extractvalue {i32, i1} %t169, 1
  br i1 %t171, label %L907, label %L908, !prof !0
L907:
  br label %L873  ; arithmetic overflow
L908:
  %t174 = icmp sge i32 %t170, 1
  %t175 = icmp sle i32 %t170, 2147483647
  %t176 = and i1 %t174, %t175
  br i1 %t176, label %L910, label %L909, !prof !1
L909:
  br label %L873  ; bound check
L910:
  store i32 %t170, ptr %next_s12157
  ; [sparrow-valkey_protocol.adb:62:10]
  ; CASE statement
  ; -- evaluate selector expression
  ; apply Data (symbol)
  %t177 = load {ptr, ptr}, ptr %data_s12151
  %a.data.178 = extractvalue {ptr, ptr} %t177, 0
  %a.bounds.179 = extractvalue {ptr, ptr} %t177, 1
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.179, i32 0
  %a1.first.181 = load i32, ptr %a1.first.addr.180
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.179, i32 1
  %a1.last.183 = load i32, ptr %a1.last.addr.182
  %t184 = load i32, ptr %position_s12152
  %a.last.185 = sext i32 %t184 to i64
  %t186 = sext i32 %a1.first.181 to i64
  %t187 = sext i32 %a1.last.183 to i64
  %index.offset.188 = sub i64 %a.last.185, %t186  ; index - first
  %t189 = sub i64 %t187, %t186
  %t190 = add i64 %t189, 1
  %t191 = icmp slt i64 %t190, 1
  %index.room.192 = select i1 %t191, i64 0, i64 %t190  ; the elements
  %index.outside.193 = icmp uge i64 %index.offset.188, %index.room.192
  br i1 %index.outside.193, label %L911, label %L912, !prof !0
L911:
  br label %L873  ; index check failed
L912:
  %t194 = sext i32 %t184 to i64
  %t195 = sext i32 %a1.first.181 to i64
  %elt.offset.196 = sub nsw i64 %t194, %t195  ; index - A'FIRST
  %a.elt.addr.197 = getelementptr inbounds i8, ptr %a.data.178, i64 %elt.offset.196  ; &A (I)
  %a.elt.198 = load i8, ptr %a.elt.addr.197  ; A (I)
  ; -- dispatch 5 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %a.elt.198, label %L918 [ i8 43, label %L914 i8 45, label %L915 i8 58, label %L916 i8 36, label %L917 i8 42, label %L917 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L914)
L914:
  ; [sparrow-valkey_protocol.adb:64:16]
  ; RETURN from Element_At
  %t200 = getelementptr i8, ptr %t199, i64 0  ; field
  store i8 0, ptr %t200
  %t202 = getelementptr i8, ptr %t199, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t202, ptr %line_s12156, i64 8, i1 false)
  %t204 = getelementptr i8, ptr %t199, i64 9  ; field
  %t205 = add i64 0, 0
  store i64 %t205, ptr %t204
  %t206 = getelementptr i8, ptr %t199, i64 17  ; field
  %t207 = load i32, ptr %next_s12157
  store i32 %t207, ptr %t206
  %t208 = load i168, ptr %t199, align 1  ; the result travels in registers
  %ss.mark.held.209 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.209)  ; leaving every secondary stack master
  ret i168 %t208
  ; -- alternative #2 body (L915)
L915:
  ; [sparrow-valkey_protocol.adb:66:16]
  ; RETURN from Element_At
  %t211 = getelementptr i8, ptr %t210, i64 0  ; field
  store i8 1, ptr %t211
  %t213 = getelementptr i8, ptr %t210, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t213, ptr %line_s12156, i64 8, i1 false)
  %t215 = getelementptr i8, ptr %t210, i64 9  ; field
  %t216 = add i64 0, 0
  store i64 %t216, ptr %t215
  %t217 = getelementptr i8, ptr %t210, i64 17  ; field
  %t218 = load i32, ptr %next_s12157
  store i32 %t218, ptr %t217
  %t219 = load i168, ptr %t210, align 1  ; the result travels in registers
  %ss.mark.held.220 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.220)  ; leaving every secondary stack master
  ret i168 %t219
  ; -- alternative #3 body (L916)
L916:
  ; [sparrow-valkey_protocol.adb:68:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.222 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.222, ptr %ss.mark.221
  ; [sparrow-valkey_protocol.adb:69:19]
  ; CONST Value : ptr
  ; apply Number_Of (function)
  ; apply Data (symbol)
  %t224 = load {ptr, ptr}, ptr %data_s12151
  %a.data.225 = extractvalue {ptr, ptr} %t224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = load i32, ptr %position_s12152
  %t232 = add i32 0, 1
  %t234 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t231, i32 %t232)
  %t235 = extractvalue {i32, i1} %t234, 0
  %t236 = extractvalue {i32, i1} %t234, 1
  br i1 %t236, label %L919, label %L920, !prof !0
L919:
  br label %L873  ; arithmetic overflow
L920:
  %t237 = load i32, ptr %last_line_s12155
  %t238 = add i32 0, 1
  %t240 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t237, i32 %t238)
  %t241 = extractvalue {i32, i1} %t240, 0
  %t242 = extractvalue {i32, i1} %t240, 1
  br i1 %t242, label %L921, label %L922, !prof !0
L921:
  br label %L873  ; arithmetic overflow
L922:
  %t243 = icmp slt i32 %t235, %a1.first.228
  %t244 = icmp sgt i32 %t235, %a1.last.230
  %t245 = or i1 %t243, %t244
  %t246 = icmp slt i32 %t241, %a1.first.228
  %t247 = or i1 %t245, %t246
  %t248 = icmp sgt i32 %t241, %a1.last.230
  %t249 = or i1 %t247, %t248
  %t250 = icmp sle i32 %t235, %t241
  %t251 = and i1 %t249, %t250
  br i1 %t251, label %L923, label %L924, !prof !0
L923:
  br label %L873  ; slice bound outside array
L924:
  %t252 = sub i32 %t235, %a1.first.228
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.225, i32 %t252  ; &A (slice'FIRST)
  %a1.first.addr.255 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t235, ptr %a1.first.addr.255
  %a1.last.addr.256 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t241, ptr %a1.last.addr.256
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t259 = call ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %fat)
  call void @llvm.memmove.p0.p0.i64(ptr %value_s12158, ptr %t259, i64 9, i1 false)
  ; [sparrow-valkey_protocol.adb:71:19]
  ; IF statement
  ; -- evaluate condition
  %t262 = getelementptr i8, ptr %value_s12158, i64 0  ; field
  %t263 = load i8, ptr %t262  ; .Valid
  %t265 = icmp ne i8 %t263, 0
  %t266 = xor i1 %t265, 1
  %t264 = zext i1 %t266 to i8
  %t267 = icmp ne i8 %t264, 0
  br i1 %t267, label %L926, label %L927  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L926:
  ; [sparrow-valkey_protocol.adb:72:22]
  ; RETURN from Element_At
  %t269 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.270 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.270)  ; leaving every secondary stack master
  ret i168 %t269
L927:
  br label %L925
  ; -- END IF
L925:
  ; [sparrow-valkey_protocol.adb:74:19]
  ; RETURN from Element_At
  %t272 = getelementptr i8, ptr %t271, i64 0  ; field
  store i8 2, ptr %t272
  %t274 = getelementptr i8, ptr %t271, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t274, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t276 = getelementptr i8, ptr %t271, i64 9  ; field
  %t278 = getelementptr i8, ptr %value_s12158, i64 0  ; field
  %t279 = load i8, ptr %t278  ; .Valid
  %t281 = icmp eq i8 %t279, 1
  br i1 %t281, label %L929, label %L928, !prof !1
L928:
  br label %L873  ; discriminant check failed
L929:
  %t282 = getelementptr i8, ptr %value_s12158, i64 1  ; field
  %t283 = load i64, ptr %t282  ; .Value
  store i64 %t283, ptr %t276
  %t284 = getelementptr i8, ptr %t271, i64 17  ; field
  %t285 = load i32, ptr %next_s12157
  store i32 %t285, ptr %t284
  %t286 = load i168, ptr %t271, align 1  ; the result travels in registers
  %ss.mark.held.287 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.287)  ; leaving every secondary stack master
  ret i168 %t286
  ; -- alternative #4 body (L917)
L917:
  ; [sparrow-valkey_protocol.adb:77:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.289 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.289, ptr %ss.mark.288
  ; [sparrow-valkey_protocol.adb:78:19]
  ; CONST Count : ptr
  ; apply Number_Of (function)
  ; apply Data (symbol)
  %t291 = load {ptr, ptr}, ptr %data_s12151
  %a.data.292 = extractvalue {ptr, ptr} %t291, 0
  %a.bounds.293 = extractvalue {ptr, ptr} %t291, 1
  %a1.first.addr.294 = getelementptr inbounds i32, ptr %a.bounds.293, i32 0
  %a1.first.295 = load i32, ptr %a1.first.addr.294
  %a1.last.addr.296 = getelementptr inbounds i32, ptr %a.bounds.293, i32 1
  %a1.last.297 = load i32, ptr %a1.last.addr.296
  %t298 = load i32, ptr %position_s12152
  %t299 = add i32 0, 1
  %t301 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t298, i32 %t299)
  %t302 = extractvalue {i32, i1} %t301, 0
  %t303 = extractvalue {i32, i1} %t301, 1
  br i1 %t303, label %L930, label %L931, !prof !0
L930:
  br label %L873  ; arithmetic overflow
L931:
  %t304 = load i32, ptr %last_line_s12155
  %t305 = add i32 0, 1
  %t307 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t304, i32 %t305)
  %t308 = extractvalue {i32, i1} %t307, 0
  %t309 = extractvalue {i32, i1} %t307, 1
  br i1 %t309, label %L932, label %L933, !prof !0
L932:
  br label %L873  ; arithmetic overflow
L933:
  %t310 = icmp slt i32 %t302, %a1.first.295
  %t311 = icmp sgt i32 %t302, %a1.last.297
  %t312 = or i1 %t310, %t311
  %t313 = icmp slt i32 %t308, %a1.first.295
  %t314 = or i1 %t312, %t313
  %t315 = icmp sgt i32 %t308, %a1.last.297
  %t316 = or i1 %t314, %t315
  %t317 = icmp sle i32 %t302, %t308
  %t318 = and i1 %t316, %t317
  br i1 %t318, label %L934, label %L935, !prof !0
L934:
  br label %L873  ; slice bound outside array
L935:
  %t319 = sub i32 %t302, %a1.first.295
  %slice.data.320 = getelementptr inbounds [1 x i8], ptr %a.data.292, i32 %t319  ; &A (slice'FIRST)
  %a1.first.addr.322 = getelementptr inbounds i32, ptr %a.bounds.slot.321, i32 0
  store i32 %t302, ptr %a1.first.addr.322
  %a1.last.addr.323 = getelementptr inbounds i32, ptr %a.bounds.slot.321, i32 1
  store i32 %t308, ptr %a1.last.addr.323
  %fat.data.324 = insertvalue {ptr, ptr} undef, ptr %slice.data.320, 0
  %fat.325 = insertvalue {ptr, ptr} %fat.data.324, ptr %a.bounds.slot.321, 1
  %t326 = call ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %fat.325)
  call void @llvm.memmove.p0.p0.i64(ptr %count_s12159, ptr %t326, i64 9, i1 false)
  ; [sparrow-valkey_protocol.adb:80:19]
  ; IF statement
  ; -- evaluate condition
  %t329 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t330 = load i8, ptr %t329  ; .Valid
  %t332 = icmp ne i8 %t330, 0
  %t333 = xor i1 %t332, 1
  %t331 = zext i1 %t333 to i8
  %t334 = icmp ne i8 %t331, 0
  br label %Lorelse_check939
Lorelse_check939:
  br i1 %t334, label %Lorelse_done938, label %Lorelse_right937
Lorelse_right937:
  %t336 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t337 = load i8, ptr %t336  ; .Valid
  %t339 = icmp eq i8 %t337, 1
  br i1 %t339, label %L941, label %L940, !prof !1
L940:
  br label %L873  ; discriminant check failed
L941:
  %t340 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t341 = load i64, ptr %t340  ; .Value
  %t342 = add i32 0, 1
  %t345 = sub nsw i32 0, %t342  ; wrapping here is erroneous or impossible
  %t347 = sext i32 %t345 to i64
  %t346 = icmp slt i64 %t341, %t347
  %t348 = zext i1 %t346 to i8
  %t349 = icmp ne i8 %t348, 0
  br label %Lorelse_merge942
Lorelse_merge942:
  br label %Lorelse_done938
Lorelse_done938:
  %t350 = phi i1 [ true, %Lorelse_check939 ], [ %t349, %Lorelse_merge942 ]
  %t351 = zext i1 %t350 to i8
  %t352 = icmp ne i8 %t351, 0
  br i1 %t352, label %L943, label %L944  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L943:
  ; [sparrow-valkey_protocol.adb:81:22]
  ; RETURN from Element_At
  %t354 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.355 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.355)  ; leaving every secondary stack master
  ret i168 %t354

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:82:19]
L944:
  %t357 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t358 = load i8, ptr %t357  ; .Valid
  %t360 = icmp eq i8 %t358, 1
  br i1 %t360, label %L946, label %L945, !prof !1
L945:
  br label %L873  ; discriminant check failed
L946:
  %t361 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t362 = load i64, ptr %t361  ; .Value
  %t363 = add i32 0, 1
  %t366 = sub nsw i32 0, %t363  ; wrapping here is erroneous or impossible
  %t368 = sext i32 %t366 to i64
  %t367 = icmp eq i64 %t362, %t368
  %t369 = zext i1 %t367 to i8
  %t370 = icmp ne i8 %t369, 0
  br i1 %t370, label %L947, label %L948  ; ELSIF cond
L947:
  ; [sparrow-valkey_protocol.adb:83:22]
  ; RETURN from Element_At
  %t372 = getelementptr i8, ptr %t371, i64 0  ; field
  store i8 4, ptr %t372
  %t374 = getelementptr i8, ptr %t371, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t374, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t376 = getelementptr i8, ptr %t371, i64 9  ; field
  %t377 = add i64 0, 0
  store i64 %t377, ptr %t376
  %t378 = getelementptr i8, ptr %t371, i64 17  ; field
  %t379 = load i32, ptr %next_s12157
  store i32 %t379, ptr %t378
  %t380 = load i168, ptr %t371, align 1  ; the result travels in registers
  %ss.mark.held.381 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.381)  ; leaving every secondary stack master
  ret i168 %t380

  ; -- ELSIF #2
  ; [sparrow-valkey_protocol.adb:84:19]
L948:
  ; apply Data (symbol)
  %t382 = load {ptr, ptr}, ptr %data_s12151
  %a.data.383 = extractvalue {ptr, ptr} %t382, 0
  %a.bounds.384 = extractvalue {ptr, ptr} %t382, 1
  %a1.first.addr.385 = getelementptr inbounds i32, ptr %a.bounds.384, i32 0
  %a1.first.386 = load i32, ptr %a1.first.addr.385
  %a1.last.addr.387 = getelementptr inbounds i32, ptr %a.bounds.384, i32 1
  %a1.last.388 = load i32, ptr %a1.last.addr.387
  %t389 = load i32, ptr %position_s12152
  %a.last.390 = sext i32 %t389 to i64
  %t391 = sext i32 %a1.first.386 to i64
  %t392 = sext i32 %a1.last.388 to i64
  %index.offset.393 = sub i64 %a.last.390, %t391  ; index - first
  %t394 = sub i64 %t392, %t391
  %t395 = add i64 %t394, 1
  %t396 = icmp slt i64 %t395, 1
  %index.room.397 = select i1 %t396, i64 0, i64 %t395  ; the elements
  %index.outside.398 = icmp uge i64 %index.offset.393, %index.room.397
  br i1 %index.outside.398, label %L949, label %L950, !prof !0
L949:
  br label %L873  ; index check failed
L950:
  %t399 = sext i32 %t389 to i64
  %t400 = sext i32 %a1.first.386 to i64
  %elt.offset.401 = sub nsw i64 %t399, %t400  ; index - A'FIRST
  %a.elt.addr.402 = getelementptr inbounds i8, ptr %a.data.383, i64 %elt.offset.401  ; &A (I)
  %a.elt.403 = load i8, ptr %a.elt.addr.402  ; A (I)
  %t404 = add i8 0, 42
  %t405 = icmp eq i8 %a.elt.403, %t404
  %t406 = zext i1 %t405 to i8
  %t407 = icmp ne i8 %t406, 0
  br i1 %t407, label %L951, label %L952  ; ELSIF cond
L951:
  ; [sparrow-valkey_protocol.adb:85:22]
  ; IF statement
  ; -- evaluate condition
  %t409 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t410 = load i8, ptr %t409  ; .Valid
  %t412 = icmp eq i8 %t410, 1
  br i1 %t412, label %L955, label %L954, !prof !1
L954:
  br label %L873  ; discriminant check failed
L955:
  %t413 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t414 = load i64, ptr %t413  ; .Value
  %t417 = sext i32 1000000 to i64
  %t416 = icmp sgt i64 %t414, %t417
  %t418 = zext i1 %t416 to i8
  %t419 = icmp ne i8 %t418, 0
  br i1 %t419, label %L956, label %L957  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L956:
  ; [sparrow-valkey_protocol.adb:86:25]
  ; RETURN from Element_At
  %t421 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.422 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.422)  ; leaving every secondary stack master
  ret i168 %t421
L957:
  br label %L953
  ; -- END IF
L953:
  ; [sparrow-valkey_protocol.adb:88:22]
  ; RETURN from Element_At
  %t424 = getelementptr i8, ptr %t423, i64 0  ; field
  store i8 5, ptr %t424
  %t426 = getelementptr i8, ptr %t423, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t426, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t428 = getelementptr i8, ptr %t423, i64 9  ; field
  %t430 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t431 = load i8, ptr %t430  ; .Valid
  %t433 = icmp eq i8 %t431, 1
  br i1 %t433, label %L959, label %L958, !prof !1
L958:
  br label %L873  ; discriminant check failed
L959:
  %t434 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t435 = load i64, ptr %t434  ; .Value
  store i64 %t435, ptr %t428
  %t436 = getelementptr i8, ptr %t423, i64 17  ; field
  %t437 = load i32, ptr %next_s12157
  store i32 %t437, ptr %t436
  %t438 = load i168, ptr %t423, align 1  ; the result travels in registers
  %ss.mark.held.439 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.439)  ; leaving every secondary stack master
  ret i168 %t438

  ; -- ELSIF #3
  ; [sparrow-valkey_protocol.adb:89:19]
L952:
  %t441 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t442 = load i8, ptr %t441  ; .Valid
  %t444 = icmp eq i8 %t442, 1
  br i1 %t444, label %L961, label %L960, !prof !1
L960:
  br label %L873  ; discriminant check failed
L961:
  %t445 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t446 = load i64, ptr %t445  ; .Value
  %t449 = sext i32 536870912 to i64
  %t448 = icmp sgt i64 %t446, %t449
  %t450 = zext i1 %t448 to i8
  %t451 = icmp ne i8 %t450, 0
  br i1 %t451, label %L962, label %L963  ; ELSIF cond
L962:
  ; [sparrow-valkey_protocol.adb:90:22]
  ; RETURN from Element_At
  %t453 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.454 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.454)  ; leaving every secondary stack master
  ret i168 %t453

  ; -- ELSIF #4
  ; [sparrow-valkey_protocol.adb:91:19]
L963:
  %t455 = load i32, ptr %next_s12157
  %t457 = load {ptr, ptr}, ptr %data_s12151
  %a.bounds.458 = extractvalue {ptr, ptr} %t457, 1
  %a1.last.addr.459 = getelementptr inbounds i32, ptr %a.bounds.458, i32 1
  %a1.last.460 = load i32, ptr %a1.last.addr.459
  %t461 = icmp sgt i32 %t455, %a1.last.460
  %t462 = zext i1 %t461 to i8
  %t463 = icmp ne i8 %t462, 0
  br label %Lorelse_check966
Lorelse_check966:
  br i1 %t463, label %Lorelse_done965, label %Lorelse_right964
Lorelse_right964:
  ; apply Long (type conversion)
  %t465 = load {ptr, ptr}, ptr %data_s12151
  %a.bounds.466 = extractvalue {ptr, ptr} %t465, 1
  %a1.last.addr.467 = getelementptr inbounds i32, ptr %a.bounds.466, i32 1
  %a1.last.468 = load i32, ptr %a1.last.addr.467
  %t469 = load i32, ptr %next_s12157
  %t471 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.468, i32 %t469)
  %t472 = extractvalue {i32, i1} %t471, 0
  %t473 = extractvalue {i32, i1} %t471, 1
  br i1 %t473, label %L967, label %L968, !prof !0
L967:
  br label %L873  ; arithmetic overflow
L968:
  %t474 = sext i32 %t472 to i64
  %t476 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t477 = load i8, ptr %t476  ; .Valid
  %t479 = icmp eq i8 %t477, 1
  br i1 %t479, label %L970, label %L969, !prof !1
L969:
  br label %L873  ; discriminant check failed
L970:
  %t480 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t481 = load i64, ptr %t480  ; .Value
  %t482 = add i32 0, 1
  %t484 = sext i32 %t482 to i64
  %t485 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t481, i64 %t484)
  %t486 = extractvalue {i64, i1} %t485, 0
  %t487 = extractvalue {i64, i1} %t485, 1
  br i1 %t487, label %L971, label %L972, !prof !0
L971:
  br label %L873  ; arithmetic overflow
L972:
  %t488 = icmp slt i64 %t474, %t486
  %t489 = zext i1 %t488 to i8
  %t490 = icmp ne i8 %t489, 0
  br label %Lorelse_merge973
Lorelse_merge973:
  br label %Lorelse_done965
Lorelse_done965:
  %t491 = phi i1 [ true, %Lorelse_check966 ], [ %t490, %Lorelse_merge973 ]
  %t492 = zext i1 %t491 to i8
  %t493 = icmp ne i8 %t492, 0
  br i1 %t493, label %L974, label %L975  ; ELSIF cond
L974:
  ; [sparrow-valkey_protocol.adb:92:22]
  ; RETURN from Element_At
  %t495 = load i168, ptr %incomplete_element_s12154, align 1  ; the result travels in registers
  %ss.mark.held.496 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.496)  ; leaving every secondary stack master
  ret i168 %t495
L975:
  br label %L936
  ; -- END IF
L936:
  ; [sparrow-valkey_protocol.adb:94:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey_protocol.adb:95:22]
  ; CONST Text_Last : i32
  %t497 = load i32, ptr %next_s12157
  ; apply NATURAL (type conversion)
  %t499 = getelementptr i8, ptr %count_s12159, i64 0  ; field
  %t500 = load i8, ptr %t499  ; .Valid
  %t502 = icmp eq i8 %t500, 1
  br i1 %t502, label %L977, label %L976, !prof !1
L976:
  br label %L873  ; discriminant check failed
L977:
  %t503 = getelementptr i8, ptr %count_s12159, i64 1  ; field
  %t504 = load i64, ptr %t503  ; .Value
  %t507 = sext i32 0 to i64
  %t508 = sext i32 2147483647 to i64
  %t509 = icmp sge i64 %t504, %t507
  %t510 = icmp sle i64 %t504, %t508
  %t511 = and i1 %t509, %t510
  br i1 %t511, label %L979, label %L978, !prof !1
L978:
  br label %L873  ; bound check
L979:
  %t512 = trunc i64 %t504 to i32
  %t514 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t497, i32 %t512)
  %t515 = extractvalue {i32, i1} %t514, 0
  %t516 = extractvalue {i32, i1} %t514, 1
  br i1 %t516, label %L980, label %L981, !prof !0
L980:
  br label %L873  ; arithmetic overflow
L981:
  %t517 = add i32 0, 1
  %t519 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t515, i32 %t517)
  %t520 = extractvalue {i32, i1} %t519, 0
  %t521 = extractvalue {i32, i1} %t519, 1
  br i1 %t521, label %L982, label %L983, !prof !0
L982:
  br label %L873  ; arithmetic overflow
L983:
  store i32 %t520, ptr %text_last_s12160
  ; [sparrow-valkey_protocol.adb:97:22]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t522 = load {ptr, ptr}, ptr %data_s12151
  %a.data.523 = extractvalue {ptr, ptr} %t522, 0
  %a.bounds.524 = extractvalue {ptr, ptr} %t522, 1
  %a1.first.addr.525 = getelementptr inbounds i32, ptr %a.bounds.524, i32 0
  %a1.first.526 = load i32, ptr %a1.first.addr.525
  %a1.last.addr.527 = getelementptr inbounds i32, ptr %a.bounds.524, i32 1
  %a1.last.528 = load i32, ptr %a1.last.addr.527
  %t529 = load i32, ptr %text_last_s12160
  %t530 = add i32 0, 1
  %t532 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t529, i32 %t530)
  %t533 = extractvalue {i32, i1} %t532, 0
  %t534 = extractvalue {i32, i1} %t532, 1
  br i1 %t534, label %L985, label %L986, !prof !0
L985:
  br label %L873  ; arithmetic overflow
L986:
  %t535 = load i32, ptr %text_last_s12160
  %t536 = add i32 0, 2
  %t538 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t535, i32 %t536)
  %t539 = extractvalue {i32, i1} %t538, 0
  %t540 = extractvalue {i32, i1} %t538, 1
  br i1 %t540, label %L987, label %L988, !prof !0
L987:
  br label %L873  ; arithmetic overflow
L988:
  %t541 = icmp slt i32 %t533, %a1.first.526
  %t542 = icmp sgt i32 %t533, %a1.last.528
  %t543 = or i1 %t541, %t542
  %t544 = icmp slt i32 %t539, %a1.first.526
  %t545 = or i1 %t543, %t544
  %t546 = icmp sgt i32 %t539, %a1.last.528
  %t547 = or i1 %t545, %t546
  %t548 = icmp sle i32 %t533, %t539
  %t549 = and i1 %t547, %t548
  br i1 %t549, label %L989, label %L990, !prof !0
L989:
  br label %L873  ; slice bound outside array
L990:
  %t550 = sub i32 %t533, %a1.first.526
  %slice.data.551 = getelementptr inbounds [1 x i8], ptr %a.data.523, i32 %t550  ; &A (slice'FIRST)
  %a1.first.addr.553 = getelementptr inbounds i32, ptr %a.bounds.slot.552, i32 0
  store i32 %t533, ptr %a1.first.addr.553
  %a1.last.addr.554 = getelementptr inbounds i32, ptr %a.bounds.slot.552, i32 1
  store i32 %t539, ptr %a1.last.addr.554
  %fat.data.555 = insertvalue {ptr, ptr} undef, ptr %slice.data.551, 0
  %fat.556 = insertvalue {ptr, ptr} %fat.data.555, ptr %a.bounds.slot.552, 1
  %t557 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds.558 = extractvalue {ptr, ptr} %fat.556, 1
  %a1.first.addr.559 = getelementptr inbounds i32, ptr %a.bounds.558, i32 0
  %a1.first.560 = load i32, ptr %a1.first.addr.559
  %a1.last.addr.561 = getelementptr inbounds i32, ptr %a.bounds.558, i32 1
  %a1.last.562 = load i32, ptr %a1.last.addr.561
  %t563 = sext i32 %a1.first.560 to i64
  %t564 = sext i32 %a1.last.562 to i64
  %t565 = sub i64 %t564, %t563
  %t566 = add i64 %t565, 1
  %t567 = icmp sgt i64 %t563, %t564
  %t568 = select i1 %t567, i64 0, i64 %t566
  %a.bounds.569 = extractvalue {ptr, ptr} %t557, 1
  %a1.first.addr.570 = getelementptr inbounds i32, ptr %a.bounds.569, i32 0
  %a1.first.571 = load i32, ptr %a1.first.addr.570
  %a1.last.addr.572 = getelementptr inbounds i32, ptr %a.bounds.569, i32 1
  %a1.last.573 = load i32, ptr %a1.last.addr.572
  %t574 = sext i32 %a1.first.571 to i64
  %t575 = sext i32 %a1.last.573 to i64
  %t576 = sub i64 %t575, %t574
  %t577 = add i64 %t576, 1
  %t578 = icmp sgt i64 %t574, %t575
  %t579 = select i1 %t578, i64 0, i64 %t577
  %t580 = icmp eq i64 %t568, %t579
  %a.data.581 = extractvalue {ptr, ptr} %fat.556, 0
  %a.data.582 = extractvalue {ptr, ptr} %t557, 0
  %t583 = icmp eq i64 %t568, 0
  %t584 = icmp eq i64 %t579, 0
  %t585 = and i1 %t583, %t584
  store i1 %t580, ptr %t586
  br i1 %t580, label %L991, label %L992
L991:
  %t587 = call i32 @memcmp (ptr %a.data.581, ptr %a.data.582, i64 %t568)
  %t588 = icmp eq i32 %t587, 0
  store i1 %t588, ptr %t586
  br label %L992
L992:
  %t589 = load i1, ptr %t586
  %t590 = or i1 %t585, %t589
  %t591 = xor i1 %t590, 1
  %t592 = zext i1 %t591 to i8
  %t593 = icmp ne i8 %t592, 0
  br i1 %t593, label %L993, label %L994  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L993:
  ; [sparrow-valkey_protocol.adb:98:25]
  ; RETURN from Element_At
  %t595 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.596 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.596)  ; leaving every secondary stack master
  ret i168 %t595
L994:
  br label %L984
  ; -- END IF
L984:
  ; [sparrow-valkey_protocol.adb:100:22]
  ; RETURN from Element_At
  %t598 = getelementptr i8, ptr %t597, i64 0  ; field
  store i8 3, ptr %t598
  %t600 = getelementptr i8, ptr %t597, i64 1  ; field
  %t601 = getelementptr i8, ptr %t600, i64 0  ; field
  %t602 = load i32, ptr %next_s12157
  store i32 %t602, ptr %t601
  %t603 = getelementptr i8, ptr %t600, i64 4  ; field
  %t604 = load i32, ptr %text_last_s12160
  store i32 %t604, ptr %t603
  %t605 = getelementptr i8, ptr %t597, i64 9  ; field
  %t606 = add i64 0, 0
  store i64 %t606, ptr %t605
  %t607 = getelementptr i8, ptr %t597, i64 17  ; field
  %t608 = load i32, ptr %text_last_s12160
  %t609 = add i32 0, 3
  %t611 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t608, i32 %t609)
  %t612 = extractvalue {i32, i1} %t611, 0
  %t613 = extractvalue {i32, i1} %t611, 1
  br i1 %t613, label %L995, label %L996, !prof !0
L995:
  br label %L873  ; arithmetic overflow
L996:
  %t616 = icmp sge i32 %t612, 1
  %t617 = icmp sle i32 %t612, 2147483647
  %t618 = and i1 %t616, %t617
  br i1 %t618, label %L998, label %L997, !prof !1
L997:
  br label %L873  ; bound check
L998:
  store i32 %t612, ptr %t607
  %t619 = load i168, ptr %t597, align 1  ; the result travels in registers
  %ss.mark.held.620 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.620)  ; leaving every secondary stack master
  ret i168 %t619
  ; -- alternative #5 body (L918)
L918:
  ; [sparrow-valkey_protocol.adb:105:16]
  ; RETURN from Element_At
  %t622 = load i168, ptr %malformed_element_s12153, align 1  ; the result travels in registers
  %ss.mark.held.623 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.623)  ; leaving every secondary stack master
  ret i168 %t622
  ; -- END CASE (L913)
L913:
  %ss.mark.held.624 = load { ptr, i64, i64 }, ptr %ss.mark.149
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.624)  ; secondary stack master left
  %ss.mark.held.625 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.625)  ; secondary stack master left
  br label %L999
L999:
  %t626 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t626)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Scan
  ; [sparrow-valkey_protocol.adb:110:4]
; ============================================================
define linkonce_odr ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr} %p0) {
entry:
  %data_s12161 = alloca {ptr, ptr}
  %position_s12162 = alloca i32
  %pending_s12163 = alloca i64
  %total_s12164 = alloca i64
  %item_s12165 = alloca [21 x i8], align 8  ; record type
  %t40 = alloca i168, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1001, label %L1000, !prof !1  ; stack extent probe
L1000:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1001
L1001:
  store {ptr, ptr} %p0, ptr %data_s12161
  ; [sparrow-valkey_protocol.adb:111:7]
  ; VAR Position : i32
  %t6 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %position_s12162
  ; [sparrow-valkey_protocol.adb:112:7]
  ; VAR Pending : i64
  %t10 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Long
  %t11 = sext i32 %t10 to i64
  store i64 %t11, ptr %pending_s12163
  ; [sparrow-valkey_protocol.adb:113:7]
  ; VAR Total : i64
  %t12 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 %t12 to i64
  store i64 %t13, ptr %total_s12164
  ; [sparrow-valkey_protocol.adb:115:7]
  ; IF statement
  ; -- evaluate condition
  %t15 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds.16 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first.18 to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = add i32 0, 0
  %t29 = sext i32 %t27 to i64
  %t28 = icmp eq i64 %t26, %t29
  %t30 = zext i1 %t28 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L1003, label %L1004  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1003:
  ; [sparrow-valkey_protocol.adb:116:10]
  ; RETURN from Scan
  %t32 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t33 = getelementptr i8, ptr %t32, i64 0  ; field
  store i8 1, ptr %t33
  ret ptr %t32
L1004:
  br label %L1002
  ; -- END IF
L1002:
  ; [sparrow-valkey_protocol.adb:118:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1005
  ; -- loop header (L1005)
L1005:
  br label %L1006
  ; -- loop body (L1006)
L1006:
  ; [sparrow-valkey_protocol.adb:119:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey_protocol.adb:120:13]
  ; CONST Item : ptr
  ; apply Element_At (function)
  %t37 = load {ptr, ptr}, ptr %data_s12161
  %t38 = load i32, ptr %position_s12162
  %t39 = call i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %t37, i32 %t38)
  store i168 %t39, ptr %t40, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12165, ptr %t40, i64 21, i1 false)
  ; [sparrow-valkey_protocol.adb:122:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t43 = getelementptr i8, ptr %item_s12165, i64 0  ; field
  %t44 = load i8, ptr %t43  ; .Kind
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t44, label %L1012 [ i8 6, label %L1009 i8 7, label %L1010 i8 5, label %L1011 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L1009)
L1009:
  ; [sparrow-valkey_protocol.adb:124:19]
  ; RETURN from Scan
  %t45 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t46 = getelementptr i8, ptr %t45, i64 0  ; field
  store i8 1, ptr %t46
  ret ptr %t45
  ; -- alternative #2 body (L1010)
L1010:
  ; [sparrow-valkey_protocol.adb:126:19]
  ; RETURN from Scan
  %t48 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t49 = getelementptr i8, ptr %t48, i64 0  ; field
  store i8 2, ptr %t49
  ret ptr %t48
  ; -- alternative #3 body (L1011)
L1011:
  ; [sparrow-valkey_protocol.adb:128:19]
  ; IF statement
  ; -- evaluate condition
  %t52 = getelementptr i8, ptr %item_s12165, i64 9  ; field
  %t53 = load i64, ptr %t52  ; .Number
  %t55 = load i64, ptr %total_s12164
  %t57 = sext i32 1000000 to i64
  %t58 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t57, i64 %t55)
  %t59 = extractvalue {i64, i1} %t58, 0
  %t60 = extractvalue {i64, i1} %t58, 1
  br i1 %t60, label %L1014, label %L1015, !prof !0
L1014:
  br label %L1016
L1016:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t61)  ; arithmetic overflow
  unreachable
L1015:
  %t62 = icmp sgt i64 %t53, %t59
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L1017, label %L1018  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1017:
  ; [sparrow-valkey_protocol.adb:129:22]
  ; RETURN from Scan
  %t65 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t66 = getelementptr i8, ptr %t65, i64 0  ; field
  store i8 2, ptr %t66
  ret ptr %t65
L1018:
  br label %L1013
  ; -- END IF
L1013:
  ; [sparrow-valkey_protocol.adb:131:19]
  ; ASSIGN Total :=
  %t68 = load i64, ptr %total_s12164
  %t70 = getelementptr i8, ptr %item_s12165, i64 9  ; field
  %t71 = load i64, ptr %t70  ; .Number
  %t73 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t68, i64 %t71)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L1019, label %L1020, !prof !0
L1019:
  br label %L1016  ; arithmetic overflow
L1020:
  store i64 %t74, ptr %total_s12164  ; assignment
  ; [sparrow-valkey_protocol.adb:132:19]
  ; ASSIGN Pending :=
  %t77 = load i64, ptr %pending_s12163
  %t78 = add i32 0, 1
  %t80 = sext i32 %t78 to i64
  %t81 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t77, i64 %t80)
  %t82 = extractvalue {i64, i1} %t81, 0
  %t83 = extractvalue {i64, i1} %t81, 1
  br i1 %t83, label %L1021, label %L1022, !prof !0
L1021:
  br label %L1016  ; arithmetic overflow
L1022:
  %t85 = getelementptr i8, ptr %item_s12165, i64 9  ; field
  %t86 = load i64, ptr %t85  ; .Number
  %t88 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t82, i64 %t86)
  %t89 = extractvalue {i64, i1} %t88, 0
  %t90 = extractvalue {i64, i1} %t88, 1
  br i1 %t90, label %L1023, label %L1024, !prof !0
L1023:
  br label %L1016  ; arithmetic overflow
L1024:
  store i64 %t89, ptr %pending_s12163  ; assignment
  br label %L1008
  ; -- alternative #4 body (L1012)
L1012:
  ; [sparrow-valkey_protocol.adb:134:19]
  ; ASSIGN Pending :=
  %t92 = load i64, ptr %pending_s12163
  %t93 = add i32 0, 1
  %t95 = sext i32 %t93 to i64
  %t96 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t92, i64 %t95)
  %t97 = extractvalue {i64, i1} %t96, 0
  %t98 = extractvalue {i64, i1} %t96, 1
  br i1 %t98, label %L1025, label %L1026, !prof !0
L1025:
  br label %L1016  ; arithmetic overflow
L1026:
  store i64 %t97, ptr %pending_s12163  ; assignment
  br label %L1008
  ; -- END CASE (L1008)
L1008:
  ; [sparrow-valkey_protocol.adb:136:13]
  ; IF statement
  ; -- evaluate condition
  %t100 = load i64, ptr %pending_s12163
  %t101 = add i32 0, 0
  %t103 = sext i32 %t101 to i64
  %t102 = icmp eq i64 %t100, %t103
  %t104 = zext i1 %t102 to i8
  %t105 = icmp ne i8 %t104, 0
  br i1 %t105, label %L1028, label %L1029  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1028:
  ; [sparrow-valkey_protocol.adb:137:16]
  ; RETURN from Scan
  %t106 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t107 = getelementptr i8, ptr %t106, i64 0  ; field
  store i8 0, ptr %t107
  %t109 = getelementptr i8, ptr %t106, i64 1  ; field
  %t111 = getelementptr i8, ptr %item_s12165, i64 17  ; field
  %t112 = load i32, ptr %t111  ; .Next
  %t114 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds.115 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %t119 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t112, i32 %a1.first.117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L1030, label %L1031, !prof !0
L1030:
  br label %L1016  ; arithmetic overflow
L1031:
  store i32 %t120, ptr %t109
  ret ptr %t106

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:138:13]
L1029:
  %t123 = getelementptr i8, ptr %item_s12165, i64 17  ; field
  %t124 = load i32, ptr %t123  ; .Next
  %t126 = load {ptr, ptr}, ptr %data_s12161
  %a.bounds.127 = extractvalue {ptr, ptr} %t126, 1
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = icmp sgt i32 %t124, %a1.last.129
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L1032, label %L1033  ; ELSIF cond
L1032:
  ; [sparrow-valkey_protocol.adb:139:16]
  ; RETURN from Scan
  %t133 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t134 = getelementptr i8, ptr %t133, i64 0  ; field
  store i8 1, ptr %t134
  ret ptr %t133

  ; -- ELSIF #2
  ; [sparrow-valkey_protocol.adb:140:13]
L1033:
  %t136 = load i64, ptr %pending_s12163
  %t137 = add i32 0, 1000001
  %t139 = sext i32 %t137 to i64
  %t138 = icmp sgt i64 %t136, %t139
  %t140 = zext i1 %t138 to i8
  %t141 = icmp ne i8 %t140, 0
  br i1 %t141, label %L1034, label %L1035  ; ELSIF cond
L1034:
  ; [sparrow-valkey_protocol.adb:141:16]
  ; RETURN from Scan
  %t142 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t143 = getelementptr i8, ptr %t142, i64 0  ; field
  store i8 2, ptr %t143
  ret ptr %t142
L1035:
  br label %L1027
  ; -- END IF
L1027:
  ; [sparrow-valkey_protocol.adb:143:13]
  ; ASSIGN Position :=
  %t146 = getelementptr i8, ptr %item_s12165, i64 17  ; field
  %t147 = load i32, ptr %t146  ; .Next
  store i32 %t147, ptr %position_s12162  ; assignment
  ; -- back to loop header
  br label %L1005
  ; -- END LOOP (L1007)
L1007:
  br label %L1036
L1036:
  %t149 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t149)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Header
  ; [sparrow-valkey_protocol.adb:148:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__valkey_protocol__header_s4000210170(i32 %p0) inlinehint {
entry:
  %count_s12166 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1038, label %L1037, !prof !1  ; stack extent probe
L1037:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1038
L1038:
  store i32 %p0, ptr %count_s12166
  ; [sparrow-valkey_protocol.adb:149:42]
  ; RETURN from Header
  %t5 = getelementptr [1 x i8], ptr @.str17, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd17, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t8 = load i32, ptr %count_s12166
  %t9 = sext i32 %t8 to i64
  %t10 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t9)
  %t11 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %t11, 0
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = sext i32 %a1.first.20 to i64
  %t37 = sext i32 %a1.last.22 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = add i64 %t35, %t41
  %t43 = sext i32 %a1.first.26 to i64
  %t44 = sext i32 %a1.last.28 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t35, 0
  %t51 = select i1 %t50, i32 %a1.first.20, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = icmp eq i64 %t42, 0
  %t53 = select i1 %t52, i32 %a1.first.26, i32 %t51  ; result low (null-left → right's low)
  %t54 = sext i32 %t53 to i64
  %t55 = add i64 %t54, %t49
  %t56 = sub i64 %t55, 1  ; low + total_len - 1
  %t57 = sext i32 %a1.last.28 to i64
  %t58 = select i1 %t52, i64 %t57, i64 %t56  ; result high (null-left → right's high)
  %t59 = icmp ne i64 %t49, 0
  %t61 = sext i32 2147483647 to i64
  %t62 = icmp sgt i64 %t58, %t61
  %t63 = and i1 %t62, %t59  ; upper-bound check (non-null result)
  br i1 %t63, label %L1039, label %L1040, !prof !0
L1039:
  br label %L1041
L1041:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; catenation result upper bound exceeds index subtype
  unreachable
L1040:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t35, i1 false)
  %t68 = getelementptr i8, ptr %a.data.67, i64 %t35
  call void @llvm.memcpy.p0.p0.i64(ptr %t68, ptr %a.data.23, i64 %t41, i1 false)
  %t69 = add i64 %t35, %t41  ; past operand 2
  %t70 = getelementptr i8, ptr %a.data.67, i64 %t69
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.29, i64 %t48, i1 false)
  %t71 = trunc i64 %t58 to i32
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  store i32 %t53, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  store i32 %t71, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; PROCEDURE Append_Argument
  ; [sparrow-valkey_protocol.adb:151:4]
; ============================================================
define linkonce_odr void @sparrow__valkey_protocol__append_argument_s3228682939(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %argument_s12168 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1043, label %L1042, !prof !1  ; stack extent probe
L1042:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1043
L1043:
  %to_s12167 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %argument_s12168
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey_protocol.adb:152:7]
  ; CALL Append
  ; apply Append (procedure)
  %t8 = getelementptr [1 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t12 = load {ptr, ptr}, ptr %argument_s12168
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = sext i32 %a1.first to i64
  %t19 = sext i32 %a1.last to i64
  %t20 = sub i64 %t19, %t18
  %t21 = add i64 %t20, 1
  %t22 = icmp sgt i64 %t18, %t19
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t23)
  %t25 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds.26 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %a.data.37 = extractvalue {ptr, ptr} %t24, 0
  %a.bounds.38 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %a.data.43 = extractvalue {ptr, ptr} %t25, 0
  %t44 = sext i32 %a1.first.28 to i64
  %t45 = sext i32 %a1.last.30 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = sext i32 %a1.first.34 to i64
  %t51 = sext i32 %a1.last.36 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = add i64 %t49, %t55
  %t57 = sext i32 %a1.first.40 to i64
  %t58 = sext i32 %a1.last.42 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = add i64 %t56, %t62
  %t64 = icmp eq i64 %t49, 0
  %t65 = select i1 %t64, i32 %a1.first.34, i32 %a1.first.28  ; result low (null-left → right's low)
  %t66 = icmp eq i64 %t56, 0
  %t67 = select i1 %t66, i32 %a1.first.40, i32 %t65  ; result low (null-left → right's low)
  %t68 = sext i32 %t67 to i64
  %t69 = add i64 %t68, %t63
  %t70 = sub i64 %t69, 1  ; low + total_len - 1
  %t71 = sext i32 %a1.last.42 to i64
  %t72 = select i1 %t66, i64 %t71, i64 %t70  ; result high (null-left → right's high)
  %t73 = icmp ne i64 %t63, 0
  %t75 = sext i32 2147483647 to i64
  %t76 = icmp sgt i64 %t72, %t75
  %t77 = and i1 %t76, %t73  ; upper-bound check (non-null result)
  br i1 %t77, label %L1044, label %L1045, !prof !0
L1044:
  br label %L1046
L1046:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t78)  ; catenation result upper bound exceeds index subtype
  unreachable
L1045:
  %a.block.bytes = add i64 %t63, 8  ; bounds and elements together
  %a.bounds.80 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.81 = getelementptr i8, ptr %a.bounds.80, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.81, ptr %a.data, i64 %t49, i1 false)
  %t82 = getelementptr i8, ptr %a.data.81, i64 %t49
  call void @llvm.memcpy.p0.p0.i64(ptr %t82, ptr %a.data.37, i64 %t55, i1 false)
  %t83 = add i64 %t49, %t55  ; past operand 2
  %t84 = getelementptr i8, ptr %a.data.81, i64 %t83
  call void @llvm.memcpy.p0.p0.i64(ptr %t84, ptr %a.data.43, i64 %t62, i1 false)
  %t85 = trunc i64 %t72 to i32
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  store i32 %t67, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  store i32 %t85, ptr %a1.last.addr.87
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %a.data.81, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr %a.bounds.80, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12167, {ptr, ptr} %fat.89)
  ; [sparrow-valkey_protocol.adb:153:7]
  ; CALL Append
  ; apply Append (procedure)
  %t91 = load {ptr, ptr}, ptr %argument_s12168
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12167, {ptr, ptr} %t91)
  ; [sparrow-valkey_protocol.adb:154:7]
  ; CALL Append
  ; apply Append (procedure)
  %t93 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12167, {ptr, ptr} %t93)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define linkonce_odr void @sparrow__valkey_protocol___elab() {
entry:
  %t6 = alloca [2 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; elaborate CRLF
  %t5 = getelementptr i8, ptr @sparrow__valkey_protocol__crlf.data, i64 0
  %t10 = zext i8 13 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L1050, label %L1049, !prof !1
L1049:
  br label %L1051
L1051:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L1050:
  %t15 = getelementptr i8, ptr %t6, i32 0
  store i8 13, ptr %t15
  %t19 = zext i8 10 to i32
  %t20 = icmp sge i32 %t19, 0
  %t21 = icmp sle i32 %t19, 255
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L1053, label %L1052, !prof !1
L1052:
  br label %L1051  ; bound check
L1053:
  %t23 = getelementptr i8, ptr %t6, i32 1
  store i8 10, ptr %t23
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 2, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.35
  %t37 = sext i32 %a1.first to i64
  %t38 = sext i32 %a1.last to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = icmp slt i64 %t42, 0
  %t44 = select i1 %t43, i64 0, i64 %t42
  call void @llvm.memmove.p0.p0.i64(ptr %t5, ptr %a.data, i64 %t44, i1 false)
  store i1 true, ptr @sparrow__valkey_protocol__element_at_s3526941882.elab  ; Element_At body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__scan_s3792768632.elab  ; Scan body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__header_s4000210170.elab  ; Header body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__append_argument_s3228682939.elab  ; Append_Argument body elaborated
  store i1 true, ptr @sparrow__valkey_protocol.elab  ; Valkey_Protocol body elaborated
  ret void
}


; String constants
@sparrow__valkey_protocol.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__element_at_s3526941882.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__scan_s3792768632.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__header_s4000210170.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__append_argument_s3228682939.elab = linkonce_odr global i1 false
@.str17 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [1 x i8] c"$", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

@sparrow__encoding__empty = external global ptr

; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)
declare void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
; ============================================================
; FUNCTION Ready
  ; [sparrow-valkey.ads:62:4]
; ============================================================
; FUNCTION Is_Connected
  ; [sparrow-valkey.ads:164:4]
; ============================================================
; FUNCTION Replies_Due
  ; [sparrow-valkey.ads:166:4]
; ============================================================
; FUNCTION Kind
  ; [sparrow-valkey.ads:168:4]
; ============================================================
; FUNCTION Number
  ; [sparrow-valkey.ads:169:4]
; ============================================================
; FUNCTION Count
  ; [sparrow-valkey.ads:170:4]

; ============================================================
; FUNCTION Server_At
  ; [sparrow-valkey.adb:20:4]
; ============================================================
define linkonce_odr ptr @sparrow__valkey__server_at_s2588335536({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 264, align 16
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t9 = alloca i32  ; finalization cursor
  %t11 = alloca ptr
  %result_s12472 = getelementptr i8, ptr %__frame_base, i64 56  ; Result in the activation record
  %t17 = alloca ptr  ; anonymous object
  store ptr null, ptr %t17
  %first_s12486 = getelementptr i8, ptr %__frame_base, i64 168  ; First in the activation record
  %last_s12487 = getelementptr i8, ptr %__frame_base, i64 172  ; Last in the activation record
  %index_s12488 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12489 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.342 = alloca { ptr, i64, i64 }
  %a.bounds.slot.375 = alloca [2 x i32]  ; bounds for 1 dims
  %t380 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %colon_s12492 = getelementptr i8, ptr %__frame_base, i64 208  ; Colon in the activation record
  %position_s12493 = alloca i32  ; loop parameter
  %t414 = alloca i32  ; finalization cursor
  %t416 = alloca ptr
  %t423 = alloca i32  ; finalization cursor
  %t425 = alloca ptr
  %t433 = alloca ptr  ; anonymous object
  store ptr null, ptr %t433
  %t436 = alloca ptr
  %t448 = alloca ptr
  %t462 = alloca ptr
  %t473 = alloca i32  ; finalization cursor
  %t475 = alloca ptr
  %a.bounds.slot.516 = alloca [2 x i32]  ; bounds for 1 dims
  %t523 = alloca ptr  ; anonymous object
  store ptr null, ptr %t523
  %t526 = alloca ptr
  %t538 = alloca ptr
  %t552 = alloca ptr
  %t563 = alloca i32  ; finalization cursor
  %t565 = alloca ptr
  %a.bounds.slot.606 = alloca [2 x i32]  ; bounds for 1 dims
  %t613 = alloca ptr  ; anonymous object
  store ptr null, ptr %t613
  %t616 = alloca ptr
  %t628 = alloca ptr
  %t642 = alloca ptr
  %ss.mark.675 = alloca { ptr, i64, i64 }
  %a.bounds.slot.700 = alloca [2 x i32]  ; bounds for 1 dims
  %t705 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %port_from_s12496 = getelementptr i8, ptr %__frame_base, i64 240  ; Port_From in the activation record
  %t707 = alloca i32  ; finalization cursor
  %t709 = alloca ptr
  %t768 = alloca i32  ; finalization cursor
  %t770 = alloca ptr
  %index_s12497 = alloca i32  ; loop parameter
  %ss.mark.782 = alloca { ptr, i64, i64 }
  %t784 = alloca i32  ; finalization cursor
  %t786 = alloca ptr
  %t806 = alloca i32  ; finalization cursor
  %t808 = alloca ptr
  %a.bounds.slot.857 = alloca [2 x i32]  ; bounds for 1 dims
  %t863 = alloca ptr  ; anonymous object
  store ptr null, ptr %t863
  %t866 = alloca ptr
  %t878 = alloca ptr
  %t892 = alloca ptr
  %index_s12498 = alloca i32  ; loop parameter
  %t1019 = alloca i32  ; finalization cursor
  %t1021 = alloca ptr
  %a.bounds.slot.1074 = alloca [2 x i32]  ; bounds for 1 dims
  %t1080 = alloca ptr  ; anonymous object
  store ptr null, ptr %t1080
  %t1083 = alloca ptr
  %t1095 = alloca ptr
  %t1109 = alloca ptr
  %a.bounds.slot.1165 = alloca [2 x i32]  ; bounds for 1 dims
  %t1218 = alloca ptr
  %t1230 = alloca ptr
  %t1240 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1082, label %L1081, !prof !1  ; stack extent probe
L1081:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1082
L1082:
  ; Frame for nested function access
  %url_s12469 = getelementptr i8, ptr %__frame_base, i64 16
  store {ptr, ptr} %p0, ptr %url_s12469
  %trust_file_s12470 = getelementptr i8, ptr %__frame_base, i64 32
  store {ptr, ptr} %p1, ptr %trust_file_s12470
  %timeout_s12471 = getelementptr i8, ptr %__frame_base, i64 48
  store i32 %p2, ptr %timeout_s12471
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L1083
L1085:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L1084
L1083:
  store i32 0, ptr %t9
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L1087
L1089:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L1088
L1087:
  ; [sparrow-valkey.adb:21:7]
  ; VAR Result : ptr
  %t14 = getelementptr i8, ptr %result_s12472, i64 81  ; field
  ; apply To_Str_Unbound (function)
  %t15 = load {ptr, ptr}, ptr %trust_file_s12470
  %t16 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t15)
          to label %L1091 unwind label %L1090
L1091:
  store ptr %t16, ptr %t17
  store i32 1, ptr %t9
  call void @llvm.memcpy.p0.p0.i64(ptr %t14, ptr %t16, i64 24, i1 false)
  store ptr null, ptr %t17
  store i32 0, ptr %t9
  %t18 = getelementptr i8, ptr %result_s12472, i64 105  ; field
  %t19 = load i32, ptr %timeout_s12471
  store i32 %t19, ptr %t18
  %t20 = getelementptr i8, ptr %result_s12472, i64 0  ; Host
  %t21 = inttoptr i64 0 to ptr
  %t22 = getelementptr i8, ptr %t20, i64 4  ; Data default
  %t24 = icmp eq ptr %t21, null
  br i1 %t24, label %L1093, label %L1092
L1092:
  %t25 = load {ptr, ptr}, ptr %t21
  br label %L1094
L1093:
  br label %L1094
L1094:
  %t23 = phi {ptr, ptr} [ %t25, %L1092 ], [ zeroinitializer, %L1093 ]
  store {ptr, ptr} %t23, ptr %t22
  %t26 = add i32 0, 0
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L1096, label %L1095, !prof !1
L1095:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  %t33 = inttoptr i64 %t32 to ptr
  store ptr %t33, ptr @__current_exception  ; bound check
  %t34 = load ptr, ptr @__pending_detail
  store ptr %t34, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1089
L1096:
  %t35 = getelementptr i8, ptr %t20, i64 20  ; Last default
  store i32 %t26, ptr %t35
  %t36 = getelementptr i8, ptr %result_s12472, i64 24  ; field
  %t37 = add i32 0, 6379
  %t40 = icmp sge i32 %t37, 0
  %t41 = icmp sle i32 %t37, 65535
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L1098, label %L1097, !prof !1
L1097:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  %t44 = inttoptr i64 %t43 to ptr
  store ptr %t44, ptr @__current_exception  ; bound check
  %t45 = load ptr, ptr @__pending_detail
  store ptr %t45, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1089
L1098:
  store i32 %t37, ptr %t36
  %t46 = getelementptr i8, ptr %result_s12472, i64 28  ; User
  %t47 = inttoptr i64 0 to ptr
  %t48 = getelementptr i8, ptr %t46, i64 4  ; Data default
  %t50 = icmp eq ptr %t47, null
  br i1 %t50, label %L1100, label %L1099
L1099:
  %t51 = load {ptr, ptr}, ptr %t47
  br label %L1101
L1100:
  br label %L1101
L1101:
  %t49 = phi {ptr, ptr} [ %t51, %L1099 ], [ zeroinitializer, %L1100 ]
  store {ptr, ptr} %t49, ptr %t48
  %t52 = add i32 0, 0
  %t55 = icmp sge i32 %t52, 0
  %t56 = icmp sle i32 %t52, 2147483647
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L1103, label %L1102, !prof !1
L1102:
  %t58 = ptrtoint ptr @__exc.constraint_error to i64
  %t59 = inttoptr i64 %t58 to ptr
  store ptr %t59, ptr @__current_exception  ; bound check
  %t60 = load ptr, ptr @__pending_detail
  store ptr %t60, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1089
L1103:
  %t61 = getelementptr i8, ptr %t46, i64 20  ; Last default
  store i32 %t52, ptr %t61
  %t62 = getelementptr i8, ptr %result_s12472, i64 52  ; Password
  %t63 = inttoptr i64 0 to ptr
  %t64 = getelementptr i8, ptr %t62, i64 4  ; Data default
  %t66 = icmp eq ptr %t63, null
  br i1 %t66, label %L1105, label %L1104
L1104:
  %t67 = load {ptr, ptr}, ptr %t63
  br label %L1106
L1105:
  br label %L1106
L1106:
  %t65 = phi {ptr, ptr} [ %t67, %L1104 ], [ zeroinitializer, %L1105 ]
  store {ptr, ptr} %t65, ptr %t64
  %t68 = add i32 0, 0
  %t71 = icmp sge i32 %t68, 0
  %t72 = icmp sle i32 %t68, 2147483647
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L1108, label %L1107, !prof !1
L1107:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  %t75 = inttoptr i64 %t74 to ptr
  store ptr %t75, ptr @__current_exception  ; bound check
  %t76 = load ptr, ptr @__pending_detail
  store ptr %t76, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1089
L1108:
  %t77 = getelementptr i8, ptr %t62, i64 20  ; Last default
  store i32 %t68, ptr %t77
  %t78 = getelementptr i8, ptr %result_s12472, i64 76  ; field
  %t79 = add i32 0, 0
  %t82 = icmp sge i32 %t79, 0
  %t83 = icmp sle i32 %t79, 2147483647
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L1110, label %L1109, !prof !1
L1109:
  %t85 = ptrtoint ptr @__exc.constraint_error to i64
  %t86 = inttoptr i64 %t85 to ptr
  store ptr %t86, ptr @__current_exception  ; bound check
  %t87 = load ptr, ptr @__pending_detail
  store ptr %t87, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1089
L1110:
  store i32 %t79, ptr %t78
  %t88 = getelementptr i8, ptr %result_s12472, i64 80  ; field
  store i8 0, ptr %t88
  store i32 1, ptr %t5
  br label %L1111
L1090:
  %t90 = landingpad { ptr, i32 }
          cleanup
  br label %L1089
L1088:
  br label %L1085  ; reraise into the enclosing frame
L1111:
  store i1 true, ptr @starts_s12473.elab  ; Starts body elaborated
  store i1 true, ptr @decoded_s12475.elab  ; Decoded body elaborated
  store i1 true, ptr @whole_s12480.elab  ; Whole body elaborated
  ; [sparrow-valkey.adb:56:7]
  ; VAR First : i32
  ; [sparrow-valkey.adb:57:7]
  ; VAR Last : i32
  %t92 = load {ptr, ptr}, ptr %url_s12469
  %a.bounds = extractvalue {ptr, ptr} %t92, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12487
  ; [sparrow-valkey.adb:59:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Starts (function)
  %t96 = getelementptr [9 x i8], ptr @.str19, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t96, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd19, 1
  %t99 = invoke i8 @starts_s12473(ptr %__frame_base, {ptr, ptr} %fat)
          to label %L1113 unwind label %L1086
L1113:
  %t100 = icmp ne i8 %t99, 0
  br label %Lorelse_check1116
Lorelse_check1116:
  br i1 %t100, label %Lorelse_done1115, label %Lorelse_right1114
Lorelse_right1114:
  ; apply Starts (function)
  %t101 = getelementptr [8 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr @.bnd20, 1
  %t104 = invoke i8 @starts_s12473(ptr %__frame_base, {ptr, ptr} %fat.103)
          to label %L1117 unwind label %L1086
L1117:
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_merge1118
Lorelse_merge1118:
  br label %Lorelse_done1115
Lorelse_done1115:
  %t106 = phi i1 [ true, %Lorelse_check1116 ], [ %t105, %Lorelse_merge1118 ]
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L1119, label %L1120  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1119:
  ; [sparrow-valkey.adb:60:10]
  ; ASSIGN First :=
  %t110 = load {ptr, ptr}, ptr %url_s12469
  %a.bounds.111 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  ; [sparrow-valkey.adb:60:32]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Starts (function)
  %t114 = getelementptr [9 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd21, 1
  %t117 = invoke i8 @starts_s12473(ptr %__frame_base, {ptr, ptr} %fat.116)
          to label %L1122 unwind label %L1086
L1122:
  %t118 = icmp ne i8 %t117, 0
  br i1 %t118, label %L1123, label %L1124  ; IF expression condition
L1123:
  %t119 = add i32 0, 9
  br label %L1125
L1125:
  br label %L1121
L1124:
  %t120 = add i32 0, 8
  br label %L1126
L1126:
  br label %L1121
L1121:
  %t121 = phi i32 [ %t119, %L1125 ], [ %t120, %L1126 ]
  %t123 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first, i32 %t121)
  %t124 = extractvalue {i32, i1} %t123, 0
  %t125 = extractvalue {i32, i1} %t123, 1
  br i1 %t125, label %L1127, label %L1128, !prof !0
L1127:
  %t126 = ptrtoint ptr @__exc.constraint_error to i64
  %t127 = inttoptr i64 %t126 to ptr
  store ptr %t127, ptr @__current_exception  ; arithmetic overflow
  %t128 = load ptr, ptr @__pending_detail
  store ptr %t128, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1128:
  %t132 = icmp sge i32 %t124, 1
  %t133 = icmp sle i32 %t124, 2147483647
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L1130, label %L1129, !prof !1
L1129:
  %t135 = ptrtoint ptr @__exc.constraint_error to i64
  %t136 = inttoptr i64 %t135 to ptr
  store ptr %t136, ptr @__current_exception  ; bound check
  %t137 = load ptr, ptr @__pending_detail
  store ptr %t137, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1130:
  store i32 %t124, ptr %first_s12486  ; assignment
  br label %L1112

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:61:7]
L1120:
  ; apply Starts (function)
  %t138 = getelementptr [10 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.139 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.140 = insertvalue {ptr, ptr} %fat.data.139, ptr @.bnd22, 1
  %t141 = invoke i8 @starts_s12473(ptr %__frame_base, {ptr, ptr} %fat.140)
          to label %L1131 unwind label %L1086
L1131:
  %t142 = icmp ne i8 %t141, 0
  br label %Lorelse_check1134
Lorelse_check1134:
  br i1 %t142, label %Lorelse_done1133, label %Lorelse_right1132
Lorelse_right1132:
  ; apply Starts (function)
  %t143 = getelementptr [9 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %t143, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr @.bnd23, 1
  %t146 = invoke i8 @starts_s12473(ptr %__frame_base, {ptr, ptr} %fat.145)
          to label %L1135 unwind label %L1086
L1135:
  %t147 = icmp ne i8 %t146, 0
  br label %Lorelse_merge1136
Lorelse_merge1136:
  br label %Lorelse_done1133
Lorelse_done1133:
  %t148 = phi i1 [ true, %Lorelse_check1134 ], [ %t147, %Lorelse_merge1136 ]
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L1137, label %L1138  ; ELSIF cond
L1137:
  ; [sparrow-valkey.adb:62:10]
  ; ASSIGN First :=
  %t152 = load {ptr, ptr}, ptr %url_s12469
  %a.bounds.153 = extractvalue {ptr, ptr} %t152, 1
  %a1.first.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 0
  %a1.first.155 = load i32, ptr %a1.first.addr.154
  ; [sparrow-valkey.adb:62:32]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Starts (function)
  %t156 = getelementptr [10 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.157 = insertvalue {ptr, ptr} undef, ptr %t156, 0
  %fat.158 = insertvalue {ptr, ptr} %fat.data.157, ptr @.bnd24, 1
  %t159 = invoke i8 @starts_s12473(ptr %__frame_base, {ptr, ptr} %fat.158)
          to label %L1140 unwind label %L1086
L1140:
  %t160 = icmp ne i8 %t159, 0
  br i1 %t160, label %L1141, label %L1142  ; IF expression condition
L1141:
  %t161 = add i32 0, 10
  br label %L1143
L1143:
  br label %L1139
L1142:
  %t162 = add i32 0, 9
  br label %L1144
L1144:
  br label %L1139
L1139:
  %t163 = phi i32 [ %t161, %L1143 ], [ %t162, %L1144 ]
  %t165 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.155, i32 %t163)
  %t166 = extractvalue {i32, i1} %t165, 0
  %t167 = extractvalue {i32, i1} %t165, 1
  br i1 %t167, label %L1145, label %L1146, !prof !0
L1145:
  %t168 = ptrtoint ptr @__exc.constraint_error to i64
  %t169 = inttoptr i64 %t168 to ptr
  store ptr %t169, ptr @__current_exception  ; arithmetic overflow
  %t170 = load ptr, ptr @__pending_detail
  store ptr %t170, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1146:
  %t174 = icmp sge i32 %t166, 1
  %t175 = icmp sle i32 %t166, 2147483647
  %t176 = and i1 %t174, %t175
  br i1 %t176, label %L1148, label %L1147, !prof !1
L1147:
  %t177 = ptrtoint ptr @__exc.constraint_error to i64
  %t178 = inttoptr i64 %t177 to ptr
  store ptr %t178, ptr @__current_exception  ; bound check
  %t179 = load ptr, ptr @__pending_detail
  store ptr %t179, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1148:
  store i32 %t166, ptr %first_s12486  ; assignment
  ; [sparrow-valkey.adb:63:10]
  ; ASSIGN .Use_Tls :=
  %t181 = getelementptr i8, ptr %result_s12472, i64 80  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t181  ; assignment
  br label %L1112
L1138:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:65:10]
  ; RAISE constraint_error
  %t183 = getelementptr [49 x i8], ptr @.str25, i64 0, i64 0
  store ptr %t183, ptr @__pending_detail  ; the next raise's message
  %t184 = ptrtoint ptr @__exc.constraint_error to i64
  %t185 = inttoptr i64 %t184 to ptr
  store ptr %t185, ptr @__current_exception  ; raise statement
  %t186 = load ptr, ptr @__pending_detail
  store ptr %t186, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
  ; -- END IF
L1112:
  ; [sparrow-valkey.adb:68:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t187 = load i32, ptr %first_s12486
  %t189 = load {ptr, ptr}, ptr %url_s12469
  %a.bounds.190 = extractvalue {ptr, ptr} %t189, 1
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.190, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t187, %a1.last.192
  br i1 %Index.range.null, label %L1152, label %L1149, !prof !5  ; -> loop.exit / loop.init
L1149:
  store i32 %t187, ptr %index_s12488
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1150
L1150:
  %t195 = load i32, ptr %index_s12488
  ; [sparrow-valkey.adb:69:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t196 = load {ptr, ptr}, ptr %url_s12469
  %a.data = extractvalue {ptr, ptr} %t196, 0
  %a.bounds.198 = extractvalue {ptr, ptr} %t196, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %t203 = load i32, ptr %index_s12488
  %a.last = sext i32 %t203 to i64
  %t205 = sext i32 %a1.first.200 to i64
  %t206 = sext i32 %a1.last.202 to i64
  %index.offset = sub i64 %a.last, %t205  ; index - first
  %t208 = sub i64 %t206, %t205
  %t209 = add i64 %t208, 1
  %t210 = icmp slt i64 %t209, 1
  %index.room = select i1 %t210, i64 0, i64 %t209  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1154, label %L1155, !prof !0
L1154:
  %t213 = ptrtoint ptr @__exc.constraint_error to i64
  %t214 = inttoptr i64 %t213 to ptr
  store ptr %t214, ptr @__current_exception  ; index check failed
  %t215 = load ptr, ptr @__pending_detail
  store ptr %t215, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1155:
  %t216 = sext i32 %t203 to i64
  %t217 = sext i32 %a1.first.200 to i64
  %elt.offset = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t221 = add i8 0, 47
  %t222 = icmp eq i8 %a.elt, %t221
  %t223 = zext i1 %t222 to i8
  %t224 = icmp ne i8 %t223, 0
  br i1 %t224, label %L1156, label %L1157  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1156:
  ; [sparrow-valkey.adb:70:13]
  ; IF statement
  ; -- evaluate condition
  %t225 = load i32, ptr %index_s12488
  %t227 = load {ptr, ptr}, ptr %url_s12469
  %a.bounds.228 = extractvalue {ptr, ptr} %t227, 1
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.228, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp slt i32 %t225, %a1.last.230
  %t232 = zext i1 %t231 to i8
  %t233 = icmp ne i8 %t232, 0
  br i1 %t233, label %L1159, label %L1160  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1159:
  ; [sparrow-valkey.adb:71:16]
  ; ASSIGN .Database :=
  %t235 = getelementptr i8, ptr %result_s12472, i64 76  ; field
  ; apply Whole (function)
  ; apply Url (symbol)
  %t236 = load {ptr, ptr}, ptr %url_s12469
  %a.data.237 = extractvalue {ptr, ptr} %t236, 0
  %a.bounds.238 = extractvalue {ptr, ptr} %t236, 1
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %a.bounds.238, i32 0
  %a1.first.240 = load i32, ptr %a1.first.addr.239
  %a1.last.addr.241 = getelementptr inbounds i32, ptr %a.bounds.238, i32 1
  %a1.last.242 = load i32, ptr %a1.last.addr.241
  %t243 = load i32, ptr %index_s12488
  %t244 = add i32 0, 1
  %t246 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t243, i32 %t244)
  %t247 = extractvalue {i32, i1} %t246, 0
  %t248 = extractvalue {i32, i1} %t246, 1
  br i1 %t248, label %L1161, label %L1162, !prof !0
L1161:
  %t249 = ptrtoint ptr @__exc.constraint_error to i64
  %t250 = inttoptr i64 %t249 to ptr
  store ptr %t250, ptr @__current_exception  ; arithmetic overflow
  %t251 = load ptr, ptr @__pending_detail
  store ptr %t251, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1162:
  %t253 = load {ptr, ptr}, ptr %url_s12469
  %a.bounds.254 = extractvalue {ptr, ptr} %t253, 1
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.254, i32 1
  %a1.last.256 = load i32, ptr %a1.last.addr.255
  %t257 = icmp slt i32 %t247, %a1.first.240
  %t258 = icmp sgt i32 %t247, %a1.last.242
  %t259 = or i1 %t257, %t258
  %t260 = icmp slt i32 %a1.last.256, %a1.first.240
  %t261 = or i1 %t259, %t260
  %t262 = icmp sgt i32 %a1.last.256, %a1.last.242
  %t263 = or i1 %t261, %t262
  %t264 = icmp sle i32 %t247, %a1.last.256
  %t265 = and i1 %t263, %t264
  br i1 %t265, label %L1163, label %L1164, !prof !0
L1163:
  %t266 = ptrtoint ptr @__exc.constraint_error to i64
  %t267 = inttoptr i64 %t266 to ptr
  store ptr %t267, ptr @__current_exception  ; slice bound outside array
  %t268 = load ptr, ptr @__pending_detail
  store ptr %t268, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1164:
  %t269 = sub i32 %t247, %a1.first.240
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.237, i32 %t269  ; &A (slice'FIRST)
  %a1.first.addr.272 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t247, ptr %a1.first.addr.272
  %a1.last.addr.273 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.256, ptr %a1.last.addr.273
  %fat.data.274 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.275 = insertvalue {ptr, ptr} %fat.data.274, ptr %a.bounds.slot, 1
  %t276 = add i32 0, 65535
  %t279 = icmp sge i32 %t276, 0
  %t280 = icmp sle i32 %t276, 2147483647
  %t281 = and i1 %t279, %t280
  br i1 %t281, label %L1166, label %L1165, !prof !1
L1165:
  %t282 = ptrtoint ptr @__exc.constraint_error to i64
  %t283 = inttoptr i64 %t282 to ptr
  store ptr %t283, ptr @__current_exception  ; bound check
  %t284 = load ptr, ptr @__pending_detail
  store ptr %t284, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1166:
  %t285 = invoke i32 @whole_s12480(ptr %__frame_base, {ptr, ptr} %fat.275, i32 %t276)
          to label %L1167 unwind label %L1086
L1167:
  store i32 %t285, ptr %t235  ; assignment
  br label %L1158
L1160:
  br label %L1158
  ; -- END IF
L1158:
  ; [sparrow-valkey.adb:73:13]
  ; ASSIGN Last :=
  %t286 = load i32, ptr %index_s12488
  %t287 = add i32 0, 1
  %t289 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t286, i32 %t287)
  %t290 = extractvalue {i32, i1} %t289, 0
  %t291 = extractvalue {i32, i1} %t289, 1
  br i1 %t291, label %L1168, label %L1169, !prof !0
L1168:
  %t292 = ptrtoint ptr @__exc.constraint_error to i64
  %t293 = inttoptr i64 %t292 to ptr
  store ptr %t293, ptr @__current_exception  ; arithmetic overflow
  %t294 = load ptr, ptr @__pending_detail
  store ptr %t294, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1169:
  %t298 = icmp sge i32 %t290, 0
  %t299 = icmp sle i32 %t290, 2147483647
  %t300 = and i1 %t298, %t299
  br i1 %t300, label %L1171, label %L1170, !prof !1
L1170:
  %t301 = ptrtoint ptr @__exc.constraint_error to i64
  %t302 = inttoptr i64 %t301 to ptr
  store ptr %t302, ptr @__current_exception  ; bound check
  %t303 = load ptr, ptr @__pending_detail
  store ptr %t303, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1171:
  store i32 %t290, ptr %last_s12487  ; assignment
  ; [sparrow-valkey.adb:74:13]
  ; EXIT (innermost loop)
  br label %L1152  ; unconditional exit
L1157:
  br label %L1153
  ; -- END IF
L1153:
  br label %L1151
L1151:
  %Index.at.last = icmp eq i32 %t195, %a1.last.192
  br i1 %Index.at.last, label %L1152, label %L1172  ; -> loop.exit / loop.inc
L1172:
  %t305 = add nsw i32 %t195, 1
  store i32 %t305, ptr %index_s12488
  br label %L1150
L1152:
  ; [sparrow-valkey.adb:78:7]
  ; FOR Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t306 = load i32, ptr %first_s12486
  %t307 = load i32, ptr %last_s12487
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.308 = icmp sgt i32 %t306, %t307
  br i1 %Index.range.null.308, label %L1176, label %L1173, !prof !5  ; -> loop.exit / loop.init
L1173:
  store i32 %t307, ptr %index_s12489
  %iteration.mark.309 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1174
L1174:
  %t310 = load i32, ptr %index_s12489
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:79:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t313 = load {ptr, ptr}, ptr %url_s12469
  %a.data.314 = extractvalue {ptr, ptr} %t313, 0
  %a.bounds.315 = extractvalue {ptr, ptr} %t313, 1
  %a1.first.addr.316 = getelementptr inbounds i32, ptr %a.bounds.315, i32 0
  %a1.first.317 = load i32, ptr %a1.first.addr.316
  %a1.last.addr.318 = getelementptr inbounds i32, ptr %a.bounds.315, i32 1
  %a1.last.319 = load i32, ptr %a1.last.addr.318
  %t320 = load i32, ptr %index_s12489
  %a.last.321 = sext i32 %t320 to i64
  %t322 = sext i32 %a1.first.317 to i64
  %t323 = sext i32 %a1.last.319 to i64
  %index.offset.324 = sub i64 %a.last.321, %t322  ; index - first
  %t325 = sub i64 %t323, %t322
  %t326 = add i64 %t325, 1
  %t327 = icmp slt i64 %t326, 1
  %index.room.328 = select i1 %t327, i64 0, i64 %t326  ; the elements
  %index.outside.329 = icmp uge i64 %index.offset.324, %index.room.328
  br i1 %index.outside.329, label %L1178, label %L1179, !prof !0
L1178:
  %t330 = ptrtoint ptr @__exc.constraint_error to i64
  %t331 = inttoptr i64 %t330 to ptr
  store ptr %t331, ptr @__current_exception  ; index check failed
  %t332 = load ptr, ptr @__pending_detail
  store ptr %t332, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1179:
  %t333 = sext i32 %t320 to i64
  %t334 = sext i32 %a1.first.317 to i64
  %elt.offset.335 = sub nsw i64 %t333, %t334  ; index - A'FIRST
  %a.elt.addr.336 = getelementptr inbounds i8, ptr %a.data.314, i64 %elt.offset.335  ; &A (I)
  %a.elt.337 = load i8, ptr %a.elt.addr.336  ; A (I)
  %t338 = add i8 0, 64
  %t339 = icmp eq i8 %a.elt.337, %t338
  %t340 = zext i1 %t339 to i8
  %t341 = icmp ne i8 %t340, 0
  br i1 %t341, label %L1180, label %L1181  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1180:
  ; [sparrow-valkey.adb:80:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.343 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.343, ptr %ss.mark.342
  %credentials__renamed_addr_s12490 = getelementptr i8, ptr %__frame_base, i64 184  ; renamed address slot in frame
  ; apply Url (symbol)
  %t344 = load {ptr, ptr}, ptr %url_s12469
  %a.data.345 = extractvalue {ptr, ptr} %t344, 0
  %a.bounds.346 = extractvalue {ptr, ptr} %t344, 1
  %a1.first.addr.347 = getelementptr inbounds i32, ptr %a.bounds.346, i32 0
  %a1.first.348 = load i32, ptr %a1.first.addr.347
  %a1.last.addr.349 = getelementptr inbounds i32, ptr %a.bounds.346, i32 1
  %a1.last.350 = load i32, ptr %a1.last.addr.349
  %t351 = load i32, ptr %first_s12486
  %t352 = load i32, ptr %index_s12489
  %t353 = add i32 0, 1
  %t355 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t352, i32 %t353)
  %t356 = extractvalue {i32, i1} %t355, 0
  %t357 = extractvalue {i32, i1} %t355, 1
  br i1 %t357, label %L1182, label %L1183, !prof !0
L1182:
  %t358 = ptrtoint ptr @__exc.constraint_error to i64
  %t359 = inttoptr i64 %t358 to ptr
  store ptr %t359, ptr @__current_exception  ; arithmetic overflow
  %t360 = load ptr, ptr @__pending_detail
  store ptr %t360, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1183:
  %t361 = icmp slt i32 %t351, %a1.first.348
  %t362 = icmp sgt i32 %t351, %a1.last.350
  %t363 = or i1 %t361, %t362
  %t364 = icmp slt i32 %t356, %a1.first.348
  %t365 = or i1 %t363, %t364
  %t366 = icmp sgt i32 %t356, %a1.last.350
  %t367 = or i1 %t365, %t366
  %t368 = icmp sle i32 %t351, %t356
  %t369 = and i1 %t367, %t368
  br i1 %t369, label %L1184, label %L1185, !prof !0
L1184:
  %t370 = ptrtoint ptr @__exc.constraint_error to i64
  %t371 = inttoptr i64 %t370 to ptr
  store ptr %t371, ptr @__current_exception  ; slice bound outside array
  %t372 = load ptr, ptr @__pending_detail
  store ptr %t372, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1185:
  %t373 = sub i32 %t351, %a1.first.348
  %slice.data.374 = getelementptr inbounds [1 x i8], ptr %a.data.345, i32 %t373  ; &A (slice'FIRST)
  %a1.first.addr.376 = getelementptr inbounds i32, ptr %a.bounds.slot.375, i32 0
  store i32 %t351, ptr %a1.first.addr.376
  %a1.last.addr.377 = getelementptr inbounds i32, ptr %a.bounds.slot.375, i32 1
  store i32 %t356, ptr %a1.last.addr.377
  %fat.data.378 = insertvalue {ptr, ptr} undef, ptr %slice.data.374, 0
  %fat.379 = insertvalue {ptr, ptr} %fat.data.378, ptr %a.bounds.slot.375, 1
  store {ptr, ptr} %fat.379, ptr %t380
  store ptr %t380, ptr %credentials__renamed_addr_s12490
  ; [sparrow-valkey.adb:82:16]
  ; VAR Colon : i32
  %t381 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t381, ptr %colon_s12492
  ; [sparrow-valkey.adb:84:16]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t382 = load ptr, ptr %credentials__renamed_addr_s12490  ; renamed address
  %fat.383 = load {ptr, ptr}, ptr %t382
  %a.bounds.384 = extractvalue {ptr, ptr} %fat.383, 1
  %a1.first.addr.385 = getelementptr inbounds i32, ptr %a.bounds.384, i32 0
  %a1.first.386 = load i32, ptr %a1.first.addr.385
  %a1.last.addr.387 = getelementptr inbounds i32, ptr %a.bounds.384, i32 1
  %a1.last.388 = load i32, ptr %a1.last.addr.387
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.386, %a1.last.388
  br i1 %Position.range.null, label %L1189, label %L1186, !prof !5  ; -> loop.exit / loop.init
L1186:
  store i32 %a1.first.386, ptr %position_s12493
  %iteration.mark.390 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1187
L1187:
  %t391 = load i32, ptr %position_s12493
  ; [sparrow-valkey.adb:85:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Credentials (symbol)
  %t392 = load ptr, ptr %credentials__renamed_addr_s12490  ; renamed address
  %fat.393 = load {ptr, ptr}, ptr %t392
  %a.data.394 = extractvalue {ptr, ptr} %fat.393, 0
  %a.bounds.395 = extractvalue {ptr, ptr} %fat.393, 1
  %a1.first.addr.396 = getelementptr inbounds i32, ptr %a.bounds.395, i32 0
  %a1.first.397 = load i32, ptr %a1.first.addr.396
  %a1.last.addr.398 = getelementptr inbounds i32, ptr %a.bounds.395, i32 1
  %a1.last.399 = load i32, ptr %a1.last.addr.398
  %t400 = load i32, ptr %position_s12493
  %t401 = sext i32 %t400 to i64
  %t402 = sext i32 %a1.first.397 to i64
  %elt.offset.403 = sub nsw i64 %t401, %t402  ; index - A'FIRST
  %a.elt.addr.404 = getelementptr inbounds i8, ptr %a.data.394, i64 %elt.offset.403  ; &A (I)
  %a.elt.405 = load i8, ptr %a.elt.addr.404  ; A (I)
  %t406 = add i8 0, 58
  %t407 = icmp eq i8 %a.elt.405, %t406
  %t408 = zext i1 %t407 to i8
  %t409 = icmp ne i8 %t408, 0
  br i1 %t409, label %L1191, label %L1192  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1191:
  ; [sparrow-valkey.adb:86:22]
  ; ASSIGN Colon :=
  %t410 = load i32, ptr %position_s12493
  store i32 %t410, ptr %colon_s12492  ; assignment
  ; [sparrow-valkey.adb:87:22]
  ; EXIT (innermost loop)
  br label %L1189  ; unconditional exit
L1192:
  br label %L1190
  ; -- END IF
L1190:
  br label %L1188
L1188:
  %Position.at.last = icmp eq i32 %t391, %a1.last.388
  br i1 %Position.at.last, label %L1189, label %L1193  ; -> loop.exit / loop.inc
L1193:
  %t413 = add nsw i32 %t391, 1
  store i32 %t413, ptr %position_s12493
  br label %L1187
L1189:
  store i32 0, ptr %t414
  %t415 = call ptr @__ada_master_current()
  store ptr %t415, ptr %t416
  br label %L1194
L1196:
  %t417 = load ptr, ptr %t416
  call void @__ada_master_unwind(ptr %t417)
  br label %L1195
L1194:
  ; [sparrow-valkey.adb:90:16]
  ; IF statement
  ; -- evaluate condition
  %t418 = load i32, ptr %colon_s12492
  %t419 = add i32 0, 0
  %t420 = icmp eq i32 %t418, %t419
  %t421 = zext i1 %t420 to i8
  %t422 = icmp ne i8 %t421, 0
  br i1 %t422, label %L1199, label %L1200  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1199:
  store i32 0, ptr %t423
  %t424 = call ptr @__ada_master_current()
  store ptr %t424, ptr %t425
  br label %L1201
L1203:
  %t426 = load ptr, ptr %t425
  call void @__ada_master_unwind(ptr %t426)
  br label %L1202
L1201:
  ; [sparrow-valkey.adb:91:19]
  ; ASSIGN .User :=
  %t428 = getelementptr i8, ptr %result_s12472, i64 28  ; field
  ; apply To_Str_Unbound (function)
  ; apply Decoded (function)
  %t429 = load ptr, ptr %credentials__renamed_addr_s12490  ; renamed address
  %fat.430 = load {ptr, ptr}, ptr %t429
  %t431 = invoke {ptr, ptr} @decoded_s12475(ptr %__frame_base, {ptr, ptr} %fat.430)
          to label %L1205 unwind label %L1204
L1205:
  %t432 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t431)
          to label %L1206 unwind label %L1204
L1206:
  store ptr %t432, ptr %t433
  store i32 1, ptr %t423
  %t435 = call ptr @__ada_master_current()
  store ptr %t435, ptr %t436
  br label %L1207
L1209:
  %t437 = load ptr, ptr %t436
  call void @__ada_master_unwind(ptr %t437)
  br label %L1208
L1207:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t428)
          to label %L1211 unwind label %L1210
L1211:
  call void @llvm.memcpy.p0.p0.i64(ptr %t428, ptr %t432, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t428)
          to label %L1212 unwind label %L1210
L1212:
  br label %L1213
L1210:
  %t438 = landingpad { ptr, i32 }
          cleanup
  br label %L1209
L1208:
  store i8 1, ptr @__finalize_failed
  br label %L1213
L1213:
  %t439 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t440 = icmp ne i8 %t439, 0
  br i1 %t440, label %L1214, label %L1215, !prof !0
L1214:
  %t441 = ptrtoint ptr @__exc.program_error to i64
  %t442 = inttoptr i64 %t441 to ptr
  store ptr %t442, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t443 = load ptr, ptr @__pending_detail
  store ptr %t443, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1203
L1215:
  br label %L1216
L1204:
  %t444 = landingpad { ptr, i32 }
          cleanup
  br label %L1203
L1202:
  %t445 = call i64 @__ada_current_exception()
  %t446 = load ptr, ptr @__reported_detail
  %t447 = call ptr @__ada_master_current()
  store ptr %t447, ptr %t448
  br label %L1217
L1219:
  %t449 = load ptr, ptr %t448
  call void @__ada_master_unwind(ptr %t449)
  br label %L1218
L1217:
  br label %L1221
L1221:
  %t450 = load i32, ptr %t423
  switch i32 %t450, label %L1222 [ i32 1, label %L1223 ]
L1223:
  store i32 0, ptr %t423
  %t451 = load ptr, ptr %t433
  %t452 = icmp ne ptr %t451, null
  br i1 %t452, label %L1224, label %L1221
L1224:
  store ptr null, ptr %t433
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t451)
          to label %L1225 unwind label %L1220
L1225:
  br label %L1221
L1220:
  %t453 = landingpad { ptr, i32 }
          cleanup
  br label %L1219
L1218:
  store i8 1, ptr @__finalize_failed
  br label %L1221
L1222:
  %t454 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t455 = icmp ne i8 %t454, 0
  br i1 %t455, label %L1226, label %L1227, !prof !0
L1226:
  %t456 = ptrtoint ptr @__exc.program_error to i64
  %t457 = inttoptr i64 %t456 to ptr
  store ptr %t457, ptr @__current_exception  ; a Finalize propagated an exception
  %t458 = load ptr, ptr @__pending_detail
  store ptr %t458, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1227:
  store ptr %t446, ptr @__pending_detail  ; its message goes on too
  %t459 = inttoptr i64 %t445 to ptr
  store ptr %t459, ptr @__current_exception  ; propagates after finalization
  %t460 = load ptr, ptr @__pending_detail
  store ptr %t460, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1216:
  %t461 = call ptr @__ada_master_current()
  store ptr %t461, ptr %t462
  br label %L1228
L1230:
  %t463 = load ptr, ptr %t462
  call void @__ada_master_unwind(ptr %t463)
  br label %L1229
L1228:
  br label %L1232
L1232:
  %t464 = load i32, ptr %t423
  switch i32 %t464, label %L1233 [ i32 1, label %L1234 ]
L1234:
  store i32 0, ptr %t423
  %t465 = load ptr, ptr %t433
  %t466 = icmp ne ptr %t465, null
  br i1 %t466, label %L1235, label %L1232
L1235:
  store ptr null, ptr %t433
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t465)
          to label %L1236 unwind label %L1231
L1236:
  br label %L1232
L1231:
  %t467 = landingpad { ptr, i32 }
          cleanup
  br label %L1230
L1229:
  store i8 1, ptr @__finalize_failed
  br label %L1232
L1233:
  %t468 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t469 = icmp ne i8 %t468, 0
  br i1 %t469, label %L1237, label %L1238, !prof !0
L1237:
  %t470 = ptrtoint ptr @__exc.program_error to i64
  %t471 = inttoptr i64 %t470 to ptr
  store ptr %t471, ptr @__current_exception  ; a Finalize propagated an exception
  %t472 = load ptr, ptr @__pending_detail
  store ptr %t472, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1238:
  br label %L1198
L1200:
  ; -- ELSE branch
  store i32 0, ptr %t473
  %t474 = call ptr @__ada_master_current()
  store ptr %t474, ptr %t475
  br label %L1239
L1241:
  %t476 = load ptr, ptr %t475
  call void @__ada_master_unwind(ptr %t476)
  br label %L1240
L1239:
  ; [sparrow-valkey.adb:93:19]
  ; ASSIGN .User :=
  %t478 = getelementptr i8, ptr %result_s12472, i64 28  ; field
  ; apply To_Str_Unbound (function)
  ; apply Decoded (function)
  ; apply Credentials (symbol)
  %t479 = load ptr, ptr %credentials__renamed_addr_s12490  ; renamed address
  %fat.480 = load {ptr, ptr}, ptr %t479
  %a.data.481 = extractvalue {ptr, ptr} %fat.480, 0
  %a.bounds.482 = extractvalue {ptr, ptr} %fat.480, 1
  %a1.first.addr.483 = getelementptr inbounds i32, ptr %a.bounds.482, i32 0
  %a1.first.484 = load i32, ptr %a1.first.addr.483
  %a1.last.addr.485 = getelementptr inbounds i32, ptr %a.bounds.482, i32 1
  %a1.last.486 = load i32, ptr %a1.last.addr.485
  %t488 = load ptr, ptr %credentials__renamed_addr_s12490  ; renamed address
  %fat.489 = load {ptr, ptr}, ptr %t488
  %a.bounds.490 = extractvalue {ptr, ptr} %fat.489, 1
  %a1.first.addr.491 = getelementptr inbounds i32, ptr %a.bounds.490, i32 0
  %a1.first.492 = load i32, ptr %a1.first.addr.491
  %t493 = load i32, ptr %colon_s12492
  %t494 = add i32 0, 1
  %t496 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t493, i32 %t494)
  %t497 = extractvalue {i32, i1} %t496, 0
  %t498 = extractvalue {i32, i1} %t496, 1
  br i1 %t498, label %L1243, label %L1244, !prof !0
L1243:
  %t499 = ptrtoint ptr @__exc.constraint_error to i64
  %t500 = inttoptr i64 %t499 to ptr
  store ptr %t500, ptr @__current_exception  ; arithmetic overflow
  %t501 = load ptr, ptr @__pending_detail
  store ptr %t501, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1241
L1244:
  %t502 = icmp slt i32 %a1.first.492, %a1.first.484
  %t503 = icmp sgt i32 %a1.first.492, %a1.last.486
  %t504 = or i1 %t502, %t503
  %t505 = icmp slt i32 %t497, %a1.first.484
  %t506 = or i1 %t504, %t505
  %t507 = icmp sgt i32 %t497, %a1.last.486
  %t508 = or i1 %t506, %t507
  %t509 = icmp sle i32 %a1.first.492, %t497
  %t510 = and i1 %t508, %t509
  br i1 %t510, label %L1245, label %L1246, !prof !0
L1245:
  %t511 = ptrtoint ptr @__exc.constraint_error to i64
  %t512 = inttoptr i64 %t511 to ptr
  store ptr %t512, ptr @__current_exception  ; slice bound outside array
  %t513 = load ptr, ptr @__pending_detail
  store ptr %t513, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1241
L1246:
  %t514 = sub i32 %a1.first.492, %a1.first.484
  %slice.data.515 = getelementptr inbounds [1 x i8], ptr %a.data.481, i32 %t514  ; &A (slice'FIRST)
  %a1.first.addr.517 = getelementptr inbounds i32, ptr %a.bounds.slot.516, i32 0
  store i32 %a1.first.492, ptr %a1.first.addr.517
  %a1.last.addr.518 = getelementptr inbounds i32, ptr %a.bounds.slot.516, i32 1
  store i32 %t497, ptr %a1.last.addr.518
  %fat.data.519 = insertvalue {ptr, ptr} undef, ptr %slice.data.515, 0
  %fat.520 = insertvalue {ptr, ptr} %fat.data.519, ptr %a.bounds.slot.516, 1
  %t521 = invoke {ptr, ptr} @decoded_s12475(ptr %__frame_base, {ptr, ptr} %fat.520)
          to label %L1247 unwind label %L1242
L1247:
  %t522 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t521)
          to label %L1248 unwind label %L1242
L1248:
  store ptr %t522, ptr %t523
  store i32 1, ptr %t473
  %t525 = call ptr @__ada_master_current()
  store ptr %t525, ptr %t526
  br label %L1249
L1251:
  %t527 = load ptr, ptr %t526
  call void @__ada_master_unwind(ptr %t527)
  br label %L1250
L1249:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t478)
          to label %L1253 unwind label %L1252
L1253:
  call void @llvm.memcpy.p0.p0.i64(ptr %t478, ptr %t522, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t478)
          to label %L1254 unwind label %L1252
L1254:
  br label %L1255
L1252:
  %t528 = landingpad { ptr, i32 }
          cleanup
  br label %L1251
L1250:
  store i8 1, ptr @__finalize_failed
  br label %L1255
L1255:
  %t529 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t530 = icmp ne i8 %t529, 0
  br i1 %t530, label %L1256, label %L1257, !prof !0
L1256:
  %t531 = ptrtoint ptr @__exc.program_error to i64
  %t532 = inttoptr i64 %t531 to ptr
  store ptr %t532, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t533 = load ptr, ptr @__pending_detail
  store ptr %t533, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1241
L1257:
  br label %L1258
L1242:
  %t534 = landingpad { ptr, i32 }
          cleanup
  br label %L1241
L1240:
  %t535 = call i64 @__ada_current_exception()
  %t536 = load ptr, ptr @__reported_detail
  %t537 = call ptr @__ada_master_current()
  store ptr %t537, ptr %t538
  br label %L1259
L1261:
  %t539 = load ptr, ptr %t538
  call void @__ada_master_unwind(ptr %t539)
  br label %L1260
L1259:
  br label %L1263
L1263:
  %t540 = load i32, ptr %t473
  switch i32 %t540, label %L1264 [ i32 1, label %L1265 ]
L1265:
  store i32 0, ptr %t473
  %t541 = load ptr, ptr %t523
  %t542 = icmp ne ptr %t541, null
  br i1 %t542, label %L1266, label %L1263
L1266:
  store ptr null, ptr %t523
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t541)
          to label %L1267 unwind label %L1262
L1267:
  br label %L1263
L1262:
  %t543 = landingpad { ptr, i32 }
          cleanup
  br label %L1261
L1260:
  store i8 1, ptr @__finalize_failed
  br label %L1263
L1264:
  %t544 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t545 = icmp ne i8 %t544, 0
  br i1 %t545, label %L1268, label %L1269, !prof !0
L1268:
  %t546 = ptrtoint ptr @__exc.program_error to i64
  %t547 = inttoptr i64 %t546 to ptr
  store ptr %t547, ptr @__current_exception  ; a Finalize propagated an exception
  %t548 = load ptr, ptr @__pending_detail
  store ptr %t548, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1269:
  store ptr %t536, ptr @__pending_detail  ; its message goes on too
  %t549 = inttoptr i64 %t535 to ptr
  store ptr %t549, ptr @__current_exception  ; propagates after finalization
  %t550 = load ptr, ptr @__pending_detail
  store ptr %t550, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1258:
  %t551 = call ptr @__ada_master_current()
  store ptr %t551, ptr %t552
  br label %L1270
L1272:
  %t553 = load ptr, ptr %t552
  call void @__ada_master_unwind(ptr %t553)
  br label %L1271
L1270:
  br label %L1274
L1274:
  %t554 = load i32, ptr %t473
  switch i32 %t554, label %L1275 [ i32 1, label %L1276 ]
L1276:
  store i32 0, ptr %t473
  %t555 = load ptr, ptr %t523
  %t556 = icmp ne ptr %t555, null
  br i1 %t556, label %L1277, label %L1274
L1277:
  store ptr null, ptr %t523
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t555)
          to label %L1278 unwind label %L1273
L1278:
  br label %L1274
L1273:
  %t557 = landingpad { ptr, i32 }
          cleanup
  br label %L1272
L1271:
  store i8 1, ptr @__finalize_failed
  br label %L1274
L1275:
  %t558 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t559 = icmp ne i8 %t558, 0
  br i1 %t559, label %L1279, label %L1280, !prof !0
L1279:
  %t560 = ptrtoint ptr @__exc.program_error to i64
  %t561 = inttoptr i64 %t560 to ptr
  store ptr %t561, ptr @__current_exception  ; a Finalize propagated an exception
  %t562 = load ptr, ptr @__pending_detail
  store ptr %t562, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1280:
  store i32 0, ptr %t563
  %t564 = call ptr @__ada_master_current()
  store ptr %t564, ptr %t565
  br label %L1281
L1283:
  %t566 = load ptr, ptr %t565
  call void @__ada_master_unwind(ptr %t566)
  br label %L1282
L1281:
  ; [sparrow-valkey.adb:94:19]
  ; ASSIGN .Password :=
  %t568 = getelementptr i8, ptr %result_s12472, i64 52  ; field
  ; apply To_Str_Unbound (function)
  ; apply Decoded (function)
  ; apply Credentials (symbol)
  %t569 = load ptr, ptr %credentials__renamed_addr_s12490  ; renamed address
  %fat.570 = load {ptr, ptr}, ptr %t569
  %a.data.571 = extractvalue {ptr, ptr} %fat.570, 0
  %a.bounds.572 = extractvalue {ptr, ptr} %fat.570, 1
  %a1.first.addr.573 = getelementptr inbounds i32, ptr %a.bounds.572, i32 0
  %a1.first.574 = load i32, ptr %a1.first.addr.573
  %a1.last.addr.575 = getelementptr inbounds i32, ptr %a.bounds.572, i32 1
  %a1.last.576 = load i32, ptr %a1.last.addr.575
  %t577 = load i32, ptr %colon_s12492
  %t578 = add i32 0, 1
  %t580 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t577, i32 %t578)
  %t581 = extractvalue {i32, i1} %t580, 0
  %t582 = extractvalue {i32, i1} %t580, 1
  br i1 %t582, label %L1285, label %L1286, !prof !0
L1285:
  %t583 = ptrtoint ptr @__exc.constraint_error to i64
  %t584 = inttoptr i64 %t583 to ptr
  store ptr %t584, ptr @__current_exception  ; arithmetic overflow
  %t585 = load ptr, ptr @__pending_detail
  store ptr %t585, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1283
L1286:
  %t587 = load ptr, ptr %credentials__renamed_addr_s12490  ; renamed address
  %fat.588 = load {ptr, ptr}, ptr %t587
  %a.bounds.589 = extractvalue {ptr, ptr} %fat.588, 1
  %a1.last.addr.590 = getelementptr inbounds i32, ptr %a.bounds.589, i32 1
  %a1.last.591 = load i32, ptr %a1.last.addr.590
  %t592 = icmp slt i32 %t581, %a1.first.574
  %t593 = icmp sgt i32 %t581, %a1.last.576
  %t594 = or i1 %t592, %t593
  %t595 = icmp slt i32 %a1.last.591, %a1.first.574
  %t596 = or i1 %t594, %t595
  %t597 = icmp sgt i32 %a1.last.591, %a1.last.576
  %t598 = or i1 %t596, %t597
  %t599 = icmp sle i32 %t581, %a1.last.591
  %t600 = and i1 %t598, %t599
  br i1 %t600, label %L1287, label %L1288, !prof !0
L1287:
  %t601 = ptrtoint ptr @__exc.constraint_error to i64
  %t602 = inttoptr i64 %t601 to ptr
  store ptr %t602, ptr @__current_exception  ; slice bound outside array
  %t603 = load ptr, ptr @__pending_detail
  store ptr %t603, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1283
L1288:
  %t604 = sub i32 %t581, %a1.first.574
  %slice.data.605 = getelementptr inbounds [1 x i8], ptr %a.data.571, i32 %t604  ; &A (slice'FIRST)
  %a1.first.addr.607 = getelementptr inbounds i32, ptr %a.bounds.slot.606, i32 0
  store i32 %t581, ptr %a1.first.addr.607
  %a1.last.addr.608 = getelementptr inbounds i32, ptr %a.bounds.slot.606, i32 1
  store i32 %a1.last.591, ptr %a1.last.addr.608
  %fat.data.609 = insertvalue {ptr, ptr} undef, ptr %slice.data.605, 0
  %fat.610 = insertvalue {ptr, ptr} %fat.data.609, ptr %a.bounds.slot.606, 1
  %t611 = invoke {ptr, ptr} @decoded_s12475(ptr %__frame_base, {ptr, ptr} %fat.610)
          to label %L1289 unwind label %L1284
L1289:
  %t612 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t611)
          to label %L1290 unwind label %L1284
L1290:
  store ptr %t612, ptr %t613
  store i32 1, ptr %t563
  %t615 = call ptr @__ada_master_current()
  store ptr %t615, ptr %t616
  br label %L1291
L1293:
  %t617 = load ptr, ptr %t616
  call void @__ada_master_unwind(ptr %t617)
  br label %L1292
L1291:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t568)
          to label %L1295 unwind label %L1294
L1295:
  call void @llvm.memcpy.p0.p0.i64(ptr %t568, ptr %t612, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t568)
          to label %L1296 unwind label %L1294
L1296:
  br label %L1297
L1294:
  %t618 = landingpad { ptr, i32 }
          cleanup
  br label %L1293
L1292:
  store i8 1, ptr @__finalize_failed
  br label %L1297
L1297:
  %t619 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t620 = icmp ne i8 %t619, 0
  br i1 %t620, label %L1298, label %L1299, !prof !0
L1298:
  %t621 = ptrtoint ptr @__exc.program_error to i64
  %t622 = inttoptr i64 %t621 to ptr
  store ptr %t622, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t623 = load ptr, ptr @__pending_detail
  store ptr %t623, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1283
L1299:
  br label %L1300
L1284:
  %t624 = landingpad { ptr, i32 }
          cleanup
  br label %L1283
L1282:
  %t625 = call i64 @__ada_current_exception()
  %t626 = load ptr, ptr @__reported_detail
  %t627 = call ptr @__ada_master_current()
  store ptr %t627, ptr %t628
  br label %L1301
L1303:
  %t629 = load ptr, ptr %t628
  call void @__ada_master_unwind(ptr %t629)
  br label %L1302
L1301:
  br label %L1305
L1305:
  %t630 = load i32, ptr %t563
  switch i32 %t630, label %L1306 [ i32 1, label %L1307 ]
L1307:
  store i32 0, ptr %t563
  %t631 = load ptr, ptr %t613
  %t632 = icmp ne ptr %t631, null
  br i1 %t632, label %L1308, label %L1305
L1308:
  store ptr null, ptr %t613
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t631)
          to label %L1309 unwind label %L1304
L1309:
  br label %L1305
L1304:
  %t633 = landingpad { ptr, i32 }
          cleanup
  br label %L1303
L1302:
  store i8 1, ptr @__finalize_failed
  br label %L1305
L1306:
  %t634 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t635 = icmp ne i8 %t634, 0
  br i1 %t635, label %L1310, label %L1311, !prof !0
L1310:
  %t636 = ptrtoint ptr @__exc.program_error to i64
  %t637 = inttoptr i64 %t636 to ptr
  store ptr %t637, ptr @__current_exception  ; a Finalize propagated an exception
  %t638 = load ptr, ptr @__pending_detail
  store ptr %t638, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1311:
  store ptr %t626, ptr @__pending_detail  ; its message goes on too
  %t639 = inttoptr i64 %t625 to ptr
  store ptr %t639, ptr @__current_exception  ; propagates after finalization
  %t640 = load ptr, ptr @__pending_detail
  store ptr %t640, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1300:
  %t641 = call ptr @__ada_master_current()
  store ptr %t641, ptr %t642
  br label %L1312
L1314:
  %t643 = load ptr, ptr %t642
  call void @__ada_master_unwind(ptr %t643)
  br label %L1313
L1312:
  br label %L1316
L1316:
  %t644 = load i32, ptr %t563
  switch i32 %t644, label %L1317 [ i32 1, label %L1318 ]
L1318:
  store i32 0, ptr %t563
  %t645 = load ptr, ptr %t613
  %t646 = icmp ne ptr %t645, null
  br i1 %t646, label %L1319, label %L1316
L1319:
  store ptr null, ptr %t613
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t645)
          to label %L1320 unwind label %L1315
L1320:
  br label %L1316
L1315:
  %t647 = landingpad { ptr, i32 }
          cleanup
  br label %L1314
L1313:
  store i8 1, ptr @__finalize_failed
  br label %L1316
L1317:
  %t648 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t649 = icmp ne i8 %t648, 0
  br i1 %t649, label %L1321, label %L1322, !prof !0
L1321:
  %t650 = ptrtoint ptr @__exc.program_error to i64
  %t651 = inttoptr i64 %t650 to ptr
  store ptr %t651, ptr @__current_exception  ; a Finalize propagated an exception
  %t652 = load ptr, ptr @__pending_detail
  store ptr %t652, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1196
L1322:
  br label %L1198
  ; -- END IF
L1198:
  br label %L1323
L1195:
  br label %L1085  ; reraise into the enclosing frame
L1323:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.342
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-valkey.adb:97:13]
  ; ASSIGN First :=
  %t654 = load i32, ptr %index_s12489
  %t655 = add i32 0, 1
  %t657 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t654, i32 %t655)
  %t658 = extractvalue {i32, i1} %t657, 0
  %t659 = extractvalue {i32, i1} %t657, 1
  br i1 %t659, label %L1324, label %L1325, !prof !0
L1324:
  %t660 = ptrtoint ptr @__exc.constraint_error to i64
  %t661 = inttoptr i64 %t660 to ptr
  store ptr %t661, ptr @__current_exception  ; arithmetic overflow
  %t662 = load ptr, ptr @__pending_detail
  store ptr %t662, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1325:
  %t666 = icmp sge i32 %t658, 1
  %t667 = icmp sle i32 %t658, 2147483647
  %t668 = and i1 %t666, %t667
  br i1 %t668, label %L1327, label %L1326, !prof !1
L1326:
  %t669 = ptrtoint ptr @__exc.constraint_error to i64
  %t670 = inttoptr i64 %t669 to ptr
  store ptr %t670, ptr @__current_exception  ; bound check
  %t671 = load ptr, ptr @__pending_detail
  store ptr %t671, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1327:
  store i32 %t658, ptr %first_s12486  ; assignment
  ; [sparrow-valkey.adb:98:13]
  ; EXIT (innermost loop)
  br label %L1176  ; unconditional exit
L1181:
  br label %L1177
  ; -- END IF
L1177:
  %ss.mark.held.672 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.672)  ; secondary stack master left
  br label %L1175
L1175:
  %Index.at.last.673 = icmp eq i32 %t310, %t306
  br i1 %Index.at.last.673, label %L1176, label %L1328  ; -> loop.exit / loop.inc
L1328:
  %t674 = sub nsw i32 %t310, 1
  store i32 %t674, ptr %index_s12489
  br label %L1174
L1176:
  ; [sparrow-valkey.adb:102:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.676 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.676, ptr %ss.mark.675
  %host_port__renamed_addr_s12494 = getelementptr i8, ptr %__frame_base, i64 216  ; renamed address slot in frame
  ; apply Url (symbol)
  %t677 = load {ptr, ptr}, ptr %url_s12469
  %a.data.678 = extractvalue {ptr, ptr} %t677, 0
  %a.bounds.679 = extractvalue {ptr, ptr} %t677, 1
  %a1.first.addr.680 = getelementptr inbounds i32, ptr %a.bounds.679, i32 0
  %a1.first.681 = load i32, ptr %a1.first.addr.680
  %a1.last.addr.682 = getelementptr inbounds i32, ptr %a.bounds.679, i32 1
  %a1.last.683 = load i32, ptr %a1.last.addr.682
  %t684 = load i32, ptr %first_s12486
  %t685 = load i32, ptr %last_s12487
  %t686 = icmp slt i32 %t684, %a1.first.681
  %t687 = icmp sgt i32 %t684, %a1.last.683
  %t688 = or i1 %t686, %t687
  %t689 = icmp slt i32 %t685, %a1.first.681
  %t690 = or i1 %t688, %t689
  %t691 = icmp sgt i32 %t685, %a1.last.683
  %t692 = or i1 %t690, %t691
  %t693 = icmp sle i32 %t684, %t685
  %t694 = and i1 %t692, %t693
  br i1 %t694, label %L1329, label %L1330, !prof !0
L1329:
  %t695 = ptrtoint ptr @__exc.constraint_error to i64
  %t696 = inttoptr i64 %t695 to ptr
  store ptr %t696, ptr @__current_exception  ; slice bound outside array
  %t697 = load ptr, ptr @__pending_detail
  store ptr %t697, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1330:
  %t698 = sub i32 %t684, %a1.first.681
  %slice.data.699 = getelementptr inbounds [1 x i8], ptr %a.data.678, i32 %t698  ; &A (slice'FIRST)
  %a1.first.addr.701 = getelementptr inbounds i32, ptr %a.bounds.slot.700, i32 0
  store i32 %t684, ptr %a1.first.addr.701
  %a1.last.addr.702 = getelementptr inbounds i32, ptr %a.bounds.slot.700, i32 1
  store i32 %t685, ptr %a1.last.addr.702
  %fat.data.703 = insertvalue {ptr, ptr} undef, ptr %slice.data.699, 0
  %fat.704 = insertvalue {ptr, ptr} %fat.data.703, ptr %a.bounds.slot.700, 1
  store {ptr, ptr} %fat.704, ptr %t705
  store ptr %t705, ptr %host_port__renamed_addr_s12494
  ; [sparrow-valkey.adb:104:10]
  ; VAR Port_From : i32
  %t706 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t706, ptr %port_from_s12496
  store i32 0, ptr %t707
  %t708 = call ptr @__ada_master_current()
  store ptr %t708, ptr %t709
  br label %L1331
L1333:
  %t710 = load ptr, ptr %t709
  call void @__ada_master_unwind(ptr %t710)
  br label %L1332
L1331:
  ; [sparrow-valkey.adb:106:10]
  ; IF statement
  ; -- evaluate condition
  %t712 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.713 = load {ptr, ptr}, ptr %t712
  %a.bounds.714 = extractvalue {ptr, ptr} %fat.713, 1
  %a1.first.addr.715 = getelementptr inbounds i32, ptr %a.bounds.714, i32 0
  %a1.first.716 = load i32, ptr %a1.first.addr.715
  %a1.last.addr.717 = getelementptr inbounds i32, ptr %a.bounds.714, i32 1
  %a1.last.718 = load i32, ptr %a1.last.addr.717
  %t719 = sext i32 %a1.first.716 to i64
  %t720 = sext i32 %a1.last.718 to i64
  %t721 = sub i64 %t720, %t719
  %t722 = add i64 %t721, 1
  %t723 = icmp sgt i64 %t719, %t720
  %t724 = select i1 %t723, i64 0, i64 %t722
  %t725 = add i32 0, 0
  %t727 = sext i32 %t725 to i64
  %t726 = icmp sgt i64 %t724, %t727
  %t728 = zext i1 %t726 to i8
  %t729 = icmp ne i8 %t728, 0
  br label %Landthen_check1338
Landthen_check1338:
  br i1 %t729, label %Landthen_right1336, label %Landthen_done1337
Landthen_right1336:
  ; apply Host_Port (symbol)
  %t730 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.731 = load {ptr, ptr}, ptr %t730
  %a.data.732 = extractvalue {ptr, ptr} %fat.731, 0
  %a.bounds.733 = extractvalue {ptr, ptr} %fat.731, 1
  %a1.first.addr.734 = getelementptr inbounds i32, ptr %a.bounds.733, i32 0
  %a1.first.735 = load i32, ptr %a1.first.addr.734
  %a1.last.addr.736 = getelementptr inbounds i32, ptr %a.bounds.733, i32 1
  %a1.last.737 = load i32, ptr %a1.last.addr.736
  %t739 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.740 = load {ptr, ptr}, ptr %t739
  %a.bounds.741 = extractvalue {ptr, ptr} %fat.740, 1
  %a1.first.addr.742 = getelementptr inbounds i32, ptr %a.bounds.741, i32 0
  %a1.first.743 = load i32, ptr %a1.first.addr.742
  %a.last.744 = sext i32 %a1.first.743 to i64
  %t745 = sext i32 %a1.first.735 to i64
  %t746 = sext i32 %a1.last.737 to i64
  %index.offset.747 = sub i64 %a.last.744, %t745  ; index - first
  %t748 = sub i64 %t746, %t745
  %t749 = add i64 %t748, 1
  %t750 = icmp slt i64 %t749, 1
  %index.room.751 = select i1 %t750, i64 0, i64 %t749  ; the elements
  %index.outside.752 = icmp uge i64 %index.offset.747, %index.room.751
  br i1 %index.outside.752, label %L1339, label %L1340, !prof !0
L1339:
  %t753 = ptrtoint ptr @__exc.constraint_error to i64
  %t754 = inttoptr i64 %t753 to ptr
  store ptr %t754, ptr @__current_exception  ; index check failed
  %t755 = load ptr, ptr @__pending_detail
  store ptr %t755, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1333
L1340:
  %t756 = sext i32 %a1.first.743 to i64
  %t757 = sext i32 %a1.first.735 to i64
  %elt.offset.758 = sub nsw i64 %t756, %t757  ; index - A'FIRST
  %a.elt.addr.759 = getelementptr inbounds i8, ptr %a.data.732, i64 %elt.offset.758  ; &A (I)
  %a.elt.760 = load i8, ptr %a.elt.addr.759  ; A (I)
  %t761 = add i8 0, 91
  %t762 = icmp eq i8 %a.elt.760, %t761
  %t763 = zext i1 %t762 to i8
  %t764 = icmp ne i8 %t763, 0
  br label %Landthen_merge1341
Landthen_merge1341:
  br label %Landthen_done1337
Landthen_done1337:
  %t765 = phi i1 [ false, %Landthen_check1338 ], [ %t764, %Landthen_merge1341 ]
  %t766 = zext i1 %t765 to i8
  %t767 = icmp ne i8 %t766, 0
  br i1 %t767, label %L1342, label %L1343  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1342:
  store i32 0, ptr %t768
  %t769 = call ptr @__ada_master_current()
  store ptr %t769, ptr %t770
  br label %L1344
L1346:
  %t771 = load ptr, ptr %t770
  call void @__ada_master_unwind(ptr %t771)
  br label %L1345
L1344:
  ; [sparrow-valkey.adb:107:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t772 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.773 = load {ptr, ptr}, ptr %t772
  %a.bounds.774 = extractvalue {ptr, ptr} %fat.773, 1
  %a1.first.addr.775 = getelementptr inbounds i32, ptr %a.bounds.774, i32 0
  %a1.first.776 = load i32, ptr %a1.first.addr.775
  %a1.last.addr.777 = getelementptr inbounds i32, ptr %a.bounds.774, i32 1
  %a1.last.778 = load i32, ptr %a1.last.addr.777
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.779 = icmp sgt i32 %a1.first.776, %a1.last.778
  br i1 %Index.range.null.779, label %L1351, label %L1348, !prof !5  ; -> loop.exit / loop.init
L1348:
  store i32 %a1.first.776, ptr %index_s12497
  %iteration.mark.780 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1349
L1349:
  %t781 = load i32, ptr %index_s12497
  %ss.mark.entry.783 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.783, ptr %ss.mark.782
  store i32 0, ptr %t784
  %t785 = call ptr @__ada_master_current()
  store ptr %t785, ptr %t786
  br label %L1352
L1354:
  %t787 = load ptr, ptr %t786
  call void @__ada_master_unwind(ptr %t787)
  br label %L1353
L1352:
  ; [sparrow-valkey.adb:108:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Host_Port (symbol)
  %t788 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.789 = load {ptr, ptr}, ptr %t788
  %a.data.790 = extractvalue {ptr, ptr} %fat.789, 0
  %a.bounds.791 = extractvalue {ptr, ptr} %fat.789, 1
  %a1.first.addr.792 = getelementptr inbounds i32, ptr %a.bounds.791, i32 0
  %a1.first.793 = load i32, ptr %a1.first.addr.792
  %a1.last.addr.794 = getelementptr inbounds i32, ptr %a.bounds.791, i32 1
  %a1.last.795 = load i32, ptr %a1.last.addr.794
  %t796 = load i32, ptr %index_s12497
  %t797 = sext i32 %t796 to i64
  %t798 = sext i32 %a1.first.793 to i64
  %elt.offset.799 = sub nsw i64 %t797, %t798  ; index - A'FIRST
  %a.elt.addr.800 = getelementptr inbounds i8, ptr %a.data.790, i64 %elt.offset.799  ; &A (I)
  %a.elt.801 = load i8, ptr %a.elt.addr.800  ; A (I)
  %t802 = add i8 0, 93
  %t803 = icmp eq i8 %a.elt.801, %t802
  %t804 = zext i1 %t803 to i8
  %t805 = icmp ne i8 %t804, 0
  br i1 %t805, label %L1357, label %L1358  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1357:
  store i32 0, ptr %t806
  %t807 = call ptr @__ada_master_current()
  store ptr %t807, ptr %t808
  br label %L1359
L1361:
  %t809 = load ptr, ptr %t808
  call void @__ada_master_unwind(ptr %t809)
  br label %L1360
L1359:
  ; [sparrow-valkey.adb:109:19]
  ; ASSIGN .Host :=
  %t811 = getelementptr i8, ptr %result_s12472, i64 0  ; field
  ; apply To_Str_Unbound (function)
  ; apply Host_Port (symbol)
  %t812 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.813 = load {ptr, ptr}, ptr %t812
  %a.data.814 = extractvalue {ptr, ptr} %fat.813, 0
  %a.bounds.815 = extractvalue {ptr, ptr} %fat.813, 1
  %a1.first.addr.816 = getelementptr inbounds i32, ptr %a.bounds.815, i32 0
  %a1.first.817 = load i32, ptr %a1.first.addr.816
  %a1.last.addr.818 = getelementptr inbounds i32, ptr %a.bounds.815, i32 1
  %a1.last.819 = load i32, ptr %a1.last.addr.818
  %t821 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.822 = load {ptr, ptr}, ptr %t821
  %a.bounds.823 = extractvalue {ptr, ptr} %fat.822, 1
  %a1.first.addr.824 = getelementptr inbounds i32, ptr %a.bounds.823, i32 0
  %a1.first.825 = load i32, ptr %a1.first.addr.824
  %t826 = add i32 0, 1
  %t828 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.825, i32 %t826)
  %t829 = extractvalue {i32, i1} %t828, 0
  %t830 = extractvalue {i32, i1} %t828, 1
  br i1 %t830, label %L1363, label %L1364, !prof !0
L1363:
  %t831 = ptrtoint ptr @__exc.constraint_error to i64
  %t832 = inttoptr i64 %t831 to ptr
  store ptr %t832, ptr @__current_exception  ; arithmetic overflow
  %t833 = load ptr, ptr @__pending_detail
  store ptr %t833, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1361
L1364:
  %t834 = load i32, ptr %index_s12497
  %t835 = add i32 0, 1
  %t837 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t834, i32 %t835)
  %t838 = extractvalue {i32, i1} %t837, 0
  %t839 = extractvalue {i32, i1} %t837, 1
  br i1 %t839, label %L1365, label %L1366, !prof !0
L1365:
  %t840 = ptrtoint ptr @__exc.constraint_error to i64
  %t841 = inttoptr i64 %t840 to ptr
  store ptr %t841, ptr @__current_exception  ; arithmetic overflow
  %t842 = load ptr, ptr @__pending_detail
  store ptr %t842, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1361
L1366:
  %t843 = icmp slt i32 %t829, %a1.first.817
  %t844 = icmp sgt i32 %t829, %a1.last.819
  %t845 = or i1 %t843, %t844
  %t846 = icmp slt i32 %t838, %a1.first.817
  %t847 = or i1 %t845, %t846
  %t848 = icmp sgt i32 %t838, %a1.last.819
  %t849 = or i1 %t847, %t848
  %t850 = icmp sle i32 %t829, %t838
  %t851 = and i1 %t849, %t850
  br i1 %t851, label %L1367, label %L1368, !prof !0
L1367:
  %t852 = ptrtoint ptr @__exc.constraint_error to i64
  %t853 = inttoptr i64 %t852 to ptr
  store ptr %t853, ptr @__current_exception  ; slice bound outside array
  %t854 = load ptr, ptr @__pending_detail
  store ptr %t854, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1361
L1368:
  %t855 = sub i32 %t829, %a1.first.817
  %slice.data.856 = getelementptr inbounds [1 x i8], ptr %a.data.814, i32 %t855  ; &A (slice'FIRST)
  %a1.first.addr.858 = getelementptr inbounds i32, ptr %a.bounds.slot.857, i32 0
  store i32 %t829, ptr %a1.first.addr.858
  %a1.last.addr.859 = getelementptr inbounds i32, ptr %a.bounds.slot.857, i32 1
  store i32 %t838, ptr %a1.last.addr.859
  %fat.data.860 = insertvalue {ptr, ptr} undef, ptr %slice.data.856, 0
  %fat.861 = insertvalue {ptr, ptr} %fat.data.860, ptr %a.bounds.slot.857, 1
  %t862 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.861)
          to label %L1369 unwind label %L1362
L1369:
  store ptr %t862, ptr %t863
  store i32 1, ptr %t806
  %t865 = call ptr @__ada_master_current()
  store ptr %t865, ptr %t866
  br label %L1370
L1372:
  %t867 = load ptr, ptr %t866
  call void @__ada_master_unwind(ptr %t867)
  br label %L1371
L1370:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t811)
          to label %L1374 unwind label %L1373
L1374:
  call void @llvm.memcpy.p0.p0.i64(ptr %t811, ptr %t862, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t811)
          to label %L1375 unwind label %L1373
L1375:
  br label %L1376
L1373:
  %t868 = landingpad { ptr, i32 }
          cleanup
  br label %L1372
L1371:
  store i8 1, ptr @__finalize_failed
  br label %L1376
L1376:
  %t869 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t870 = icmp ne i8 %t869, 0
  br i1 %t870, label %L1377, label %L1378, !prof !0
L1377:
  %t871 = ptrtoint ptr @__exc.program_error to i64
  %t872 = inttoptr i64 %t871 to ptr
  store ptr %t872, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t873 = load ptr, ptr @__pending_detail
  store ptr %t873, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1361
L1378:
  br label %L1379
L1362:
  %t874 = landingpad { ptr, i32 }
          cleanup
  br label %L1361
L1360:
  %t875 = call i64 @__ada_current_exception()
  %t876 = load ptr, ptr @__reported_detail
  %t877 = call ptr @__ada_master_current()
  store ptr %t877, ptr %t878
  br label %L1380
L1382:
  %t879 = load ptr, ptr %t878
  call void @__ada_master_unwind(ptr %t879)
  br label %L1381
L1380:
  br label %L1384
L1384:
  %t880 = load i32, ptr %t806
  switch i32 %t880, label %L1385 [ i32 1, label %L1386 ]
L1386:
  store i32 0, ptr %t806
  %t881 = load ptr, ptr %t863
  %t882 = icmp ne ptr %t881, null
  br i1 %t882, label %L1387, label %L1384
L1387:
  store ptr null, ptr %t863
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t881)
          to label %L1388 unwind label %L1383
L1388:
  br label %L1384
L1383:
  %t883 = landingpad { ptr, i32 }
          cleanup
  br label %L1382
L1381:
  store i8 1, ptr @__finalize_failed
  br label %L1384
L1385:
  %t884 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t885 = icmp ne i8 %t884, 0
  br i1 %t885, label %L1389, label %L1390, !prof !0
L1389:
  %t886 = ptrtoint ptr @__exc.program_error to i64
  %t887 = inttoptr i64 %t886 to ptr
  store ptr %t887, ptr @__current_exception  ; a Finalize propagated an exception
  %t888 = load ptr, ptr @__pending_detail
  store ptr %t888, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1390:
  store ptr %t876, ptr @__pending_detail  ; its message goes on too
  %t889 = inttoptr i64 %t875 to ptr
  store ptr %t889, ptr @__current_exception  ; propagates after finalization
  %t890 = load ptr, ptr @__pending_detail
  store ptr %t890, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1379:
  %t891 = call ptr @__ada_master_current()
  store ptr %t891, ptr %t892
  br label %L1391
L1393:
  %t893 = load ptr, ptr %t892
  call void @__ada_master_unwind(ptr %t893)
  br label %L1392
L1391:
  br label %L1395
L1395:
  %t894 = load i32, ptr %t806
  switch i32 %t894, label %L1396 [ i32 1, label %L1397 ]
L1397:
  store i32 0, ptr %t806
  %t895 = load ptr, ptr %t863
  %t896 = icmp ne ptr %t895, null
  br i1 %t896, label %L1398, label %L1395
L1398:
  store ptr null, ptr %t863
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t895)
          to label %L1399 unwind label %L1394
L1399:
  br label %L1395
L1394:
  %t897 = landingpad { ptr, i32 }
          cleanup
  br label %L1393
L1392:
  store i8 1, ptr @__finalize_failed
  br label %L1395
L1396:
  %t898 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t899 = icmp ne i8 %t898, 0
  br i1 %t899, label %L1400, label %L1401, !prof !0
L1400:
  %t900 = ptrtoint ptr @__exc.program_error to i64
  %t901 = inttoptr i64 %t900 to ptr
  store ptr %t901, ptr @__current_exception  ; a Finalize propagated an exception
  %t902 = load ptr, ptr @__pending_detail
  store ptr %t902, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1401:
  ; [sparrow-valkey.adb:110:19]
  ; IF statement
  ; -- evaluate condition
  %t903 = load i32, ptr %index_s12497
  %t905 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.906 = load {ptr, ptr}, ptr %t905
  %a.bounds.907 = extractvalue {ptr, ptr} %fat.906, 1
  %a1.last.addr.908 = getelementptr inbounds i32, ptr %a.bounds.907, i32 1
  %a1.last.909 = load i32, ptr %a1.last.addr.908
  %t910 = icmp slt i32 %t903, %a1.last.909
  %t911 = zext i1 %t910 to i8
  %t912 = icmp ne i8 %t911, 0
  br i1 %t912, label %L1403, label %L1404  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1403:
  ; [sparrow-valkey.adb:111:22]
  ; IF statement
  ; -- evaluate condition
  ; apply Host_Port (symbol)
  %t913 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.914 = load {ptr, ptr}, ptr %t913
  %a.data.915 = extractvalue {ptr, ptr} %fat.914, 0
  %a.bounds.916 = extractvalue {ptr, ptr} %fat.914, 1
  %a1.first.addr.917 = getelementptr inbounds i32, ptr %a.bounds.916, i32 0
  %a1.first.918 = load i32, ptr %a1.first.addr.917
  %a1.last.addr.919 = getelementptr inbounds i32, ptr %a.bounds.916, i32 1
  %a1.last.920 = load i32, ptr %a1.last.addr.919
  %t921 = load i32, ptr %index_s12497
  %t922 = add i32 0, 1
  %t924 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t921, i32 %t922)
  %t925 = extractvalue {i32, i1} %t924, 0
  %t926 = extractvalue {i32, i1} %t924, 1
  br i1 %t926, label %L1406, label %L1407, !prof !0
L1406:
  %t927 = ptrtoint ptr @__exc.constraint_error to i64
  %t928 = inttoptr i64 %t927 to ptr
  store ptr %t928, ptr @__current_exception  ; arithmetic overflow
  %t929 = load ptr, ptr @__pending_detail
  store ptr %t929, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1407:
  %a.last.930 = sext i32 %t925 to i64
  %t931 = sext i32 %a1.first.918 to i64
  %t932 = sext i32 %a1.last.920 to i64
  %index.offset.933 = sub i64 %a.last.930, %t931  ; index - first
  %t934 = sub i64 %t932, %t931
  %t935 = add i64 %t934, 1
  %t936 = icmp slt i64 %t935, 1
  %index.room.937 = select i1 %t936, i64 0, i64 %t935  ; the elements
  %index.outside.938 = icmp uge i64 %index.offset.933, %index.room.937
  br i1 %index.outside.938, label %L1408, label %L1409, !prof !0
L1408:
  %t939 = ptrtoint ptr @__exc.constraint_error to i64
  %t940 = inttoptr i64 %t939 to ptr
  store ptr %t940, ptr @__current_exception  ; index check failed
  %t941 = load ptr, ptr @__pending_detail
  store ptr %t941, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1409:
  %t942 = sext i32 %t925 to i64
  %t943 = sext i32 %a1.first.918 to i64
  %elt.offset.944 = sub nsw i64 %t942, %t943  ; index - A'FIRST
  %a.elt.addr.945 = getelementptr inbounds i8, ptr %a.data.915, i64 %elt.offset.944  ; &A (I)
  %a.elt.946 = load i8, ptr %a.elt.addr.945  ; A (I)
  %t947 = add i8 0, 58
  %t948 = icmp ne i8 %a.elt.946, %t947
  %t949 = zext i1 %t948 to i8
  %t950 = icmp ne i8 %t949, 0
  br i1 %t950, label %L1410, label %L1411  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1410:
  ; [sparrow-valkey.adb:112:25]
  ; RAISE constraint_error
  %t951 = getelementptr [29 x i8], ptr @.str26, i64 0, i64 0
  store ptr %t951, ptr @__pending_detail  ; the next raise's message
  %t952 = ptrtoint ptr @__exc.constraint_error to i64
  %t953 = inttoptr i64 %t952 to ptr
  store ptr %t953, ptr @__current_exception  ; raise statement
  %t954 = load ptr, ptr @__pending_detail
  store ptr %t954, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1411:
  br label %L1405
  ; -- END IF
L1405:
  ; [sparrow-valkey.adb:114:22]
  ; ASSIGN Port_From :=
  %t955 = load i32, ptr %index_s12497
  %t956 = add i32 0, 1
  %t958 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t955, i32 %t956)
  %t959 = extractvalue {i32, i1} %t958, 0
  %t960 = extractvalue {i32, i1} %t958, 1
  br i1 %t960, label %L1412, label %L1413, !prof !0
L1412:
  %t961 = ptrtoint ptr @__exc.constraint_error to i64
  %t962 = inttoptr i64 %t961 to ptr
  store ptr %t962, ptr @__current_exception  ; arithmetic overflow
  %t963 = load ptr, ptr @__pending_detail
  store ptr %t963, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1413:
  %t967 = icmp sge i32 %t959, 0
  %t968 = icmp sle i32 %t959, 2147483647
  %t969 = and i1 %t967, %t968
  br i1 %t969, label %L1415, label %L1414, !prof !1
L1414:
  %t970 = ptrtoint ptr @__exc.constraint_error to i64
  %t971 = inttoptr i64 %t970 to ptr
  store ptr %t971, ptr @__current_exception  ; bound check
  %t972 = load ptr, ptr @__pending_detail
  store ptr %t972, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1354
L1415:
  store i32 %t959, ptr %port_from_s12496  ; assignment
  br label %L1402
L1404:
  br label %L1402
  ; -- END IF
L1402:
  ; [sparrow-valkey.adb:116:19]
  ; EXIT (innermost loop)
  br label %L1351  ; unconditional exit
L1358:
  br label %L1356
  ; -- END IF
L1356:
  br label %L1416
L1353:
  br label %L1346  ; reraise into the enclosing frame
L1416:
  %ss.mark.held.973 = load { ptr, i64, i64 }, ptr %ss.mark.782
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.973)  ; secondary stack master left
  br label %L1350
L1350:
  %Index.at.last.974 = icmp eq i32 %t781, %a1.last.778
  br i1 %Index.at.last.974, label %L1351, label %L1417  ; -> loop.exit / loop.inc
L1417:
  %t975 = add nsw i32 %t781, 1
  store i32 %t975, ptr %index_s12497
  br label %L1349
L1351:
  br label %L1418
L1345:
  br label %L1333  ; reraise into the enclosing frame
L1418:
  ; [sparrow-valkey.adb:119:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t977 = getelementptr i8, ptr %result_s12472, i64 0  ; field
  %t978 = invoke i32 @sparrow__strings__length_s4131204560(ptr %t977)
          to label %L1420 unwind label %L1334
L1420:
  %t979 = add i32 0, 0
  %t980 = icmp eq i32 %t978, %t979
  %t981 = zext i1 %t980 to i8
  %t982 = icmp ne i8 %t981, 0
  br i1 %t982, label %L1421, label %L1422  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1421:
  ; [sparrow-valkey.adb:120:16]
  ; RAISE constraint_error
  %t983 = getelementptr [29 x i8], ptr @.str27, i64 0, i64 0
  store ptr %t983, ptr @__pending_detail  ; the next raise's message
  %t984 = ptrtoint ptr @__exc.constraint_error to i64
  %t985 = inttoptr i64 %t984 to ptr
  store ptr %t985, ptr @__current_exception  ; raise statement
  %t986 = load ptr, ptr @__pending_detail
  store ptr %t986, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1333
L1422:
  br label %L1419
  ; -- END IF
L1419:
  br label %L1335
L1343:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:123:13]
  ; FOR Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t987 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.988 = load {ptr, ptr}, ptr %t987
  %a.bounds.989 = extractvalue {ptr, ptr} %fat.988, 1
  %a1.first.addr.990 = getelementptr inbounds i32, ptr %a.bounds.989, i32 0
  %a1.first.991 = load i32, ptr %a1.first.addr.990
  %a1.last.addr.992 = getelementptr inbounds i32, ptr %a.bounds.989, i32 1
  %a1.last.993 = load i32, ptr %a1.last.addr.992
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.994 = icmp sgt i32 %a1.first.991, %a1.last.993
  br i1 %Index.range.null.994, label %L1426, label %L1423, !prof !5  ; -> loop.exit / loop.init
L1423:
  store i32 %a1.last.993, ptr %index_s12498
  %iteration.mark.995 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1424
L1424:
  %t996 = load i32, ptr %index_s12498
  ; [sparrow-valkey.adb:124:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Host_Port (symbol)
  %t997 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.998 = load {ptr, ptr}, ptr %t997
  %a.data.999 = extractvalue {ptr, ptr} %fat.998, 0
  %a.bounds.1000 = extractvalue {ptr, ptr} %fat.998, 1
  %a1.first.addr.1001 = getelementptr inbounds i32, ptr %a.bounds.1000, i32 0
  %a1.first.1002 = load i32, ptr %a1.first.addr.1001
  %a1.last.addr.1003 = getelementptr inbounds i32, ptr %a.bounds.1000, i32 1
  %a1.last.1004 = load i32, ptr %a1.last.addr.1003
  %t1005 = load i32, ptr %index_s12498
  %t1006 = sext i32 %t1005 to i64
  %t1007 = sext i32 %a1.first.1002 to i64
  %elt.offset.1008 = sub nsw i64 %t1006, %t1007  ; index - A'FIRST
  %a.elt.addr.1009 = getelementptr inbounds i8, ptr %a.data.999, i64 %elt.offset.1008  ; &A (I)
  %a.elt.1010 = load i8, ptr %a.elt.addr.1009  ; A (I)
  %t1011 = add i8 0, 58
  %t1012 = icmp eq i8 %a.elt.1010, %t1011
  %t1013 = zext i1 %t1012 to i8
  %t1014 = icmp ne i8 %t1013, 0
  br i1 %t1014, label %L1428, label %L1429  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1428:
  ; [sparrow-valkey.adb:125:19]
  ; ASSIGN Port_From :=
  %t1015 = load i32, ptr %index_s12498
  store i32 %t1015, ptr %port_from_s12496  ; assignment
  ; [sparrow-valkey.adb:126:19]
  ; EXIT (innermost loop)
  br label %L1426  ; unconditional exit
L1429:
  br label %L1427
  ; -- END IF
L1427:
  br label %L1425
L1425:
  %Index.at.last.1017 = icmp eq i32 %t996, %a1.first.991
  br i1 %Index.at.last.1017, label %L1426, label %L1430  ; -> loop.exit / loop.inc
L1430:
  %t1018 = sub nsw i32 %t996, 1
  store i32 %t1018, ptr %index_s12498
  br label %L1424
L1426:
  store i32 0, ptr %t1019
  %t1020 = call ptr @__ada_master_current()
  store ptr %t1020, ptr %t1021
  br label %L1431
L1433:
  %t1022 = load ptr, ptr %t1021
  call void @__ada_master_unwind(ptr %t1022)
  br label %L1432
L1431:
  ; [sparrow-valkey.adb:129:13]
  ; ASSIGN .Host :=
  %t1024 = getelementptr i8, ptr %result_s12472, i64 0  ; field
  ; apply To_Str_Unbound (function)
  ; apply Host_Port (symbol)
  %t1025 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.1026 = load {ptr, ptr}, ptr %t1025
  %a.data.1027 = extractvalue {ptr, ptr} %fat.1026, 0
  %a.bounds.1028 = extractvalue {ptr, ptr} %fat.1026, 1
  %a1.first.addr.1029 = getelementptr inbounds i32, ptr %a.bounds.1028, i32 0
  %a1.first.1030 = load i32, ptr %a1.first.addr.1029
  %a1.last.addr.1031 = getelementptr inbounds i32, ptr %a.bounds.1028, i32 1
  %a1.last.1032 = load i32, ptr %a1.last.addr.1031
  %t1034 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.1035 = load {ptr, ptr}, ptr %t1034
  %a.bounds.1036 = extractvalue {ptr, ptr} %fat.1035, 1
  %a1.first.addr.1037 = getelementptr inbounds i32, ptr %a.bounds.1036, i32 0
  %a1.first.1038 = load i32, ptr %a1.first.addr.1037
  ; [sparrow-valkey.adb:130:47]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t1039 = load i32, ptr %port_from_s12496
  %t1040 = add i32 0, 0
  %t1041 = icmp eq i32 %t1039, %t1040
  %t1042 = zext i1 %t1041 to i8
  %t1043 = icmp ne i8 %t1042, 0
  br i1 %t1043, label %L1436, label %L1437  ; IF expression condition
L1436:
  %t1045 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.1046 = load {ptr, ptr}, ptr %t1045
  %a.bounds.1047 = extractvalue {ptr, ptr} %fat.1046, 1
  %a1.last.addr.1048 = getelementptr inbounds i32, ptr %a.bounds.1047, i32 1
  %a1.last.1049 = load i32, ptr %a1.last.addr.1048
  br label %L1438
L1438:
  br label %L1435
L1437:
  %t1050 = load i32, ptr %port_from_s12496
  %t1051 = add i32 0, 1
  %t1053 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1050, i32 %t1051)
  %t1054 = extractvalue {i32, i1} %t1053, 0
  %t1055 = extractvalue {i32, i1} %t1053, 1
  br i1 %t1055, label %L1439, label %L1440, !prof !0
L1439:
  %t1056 = ptrtoint ptr @__exc.constraint_error to i64
  %t1057 = inttoptr i64 %t1056 to ptr
  store ptr %t1057, ptr @__current_exception  ; arithmetic overflow
  %t1058 = load ptr, ptr @__pending_detail
  store ptr %t1058, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1433
L1440:
  br label %L1441
L1441:
  br label %L1435
L1435:
  %t1059 = phi i32 [ %a1.last.1049, %L1438 ], [ %t1054, %L1441 ]
  %t1060 = icmp slt i32 %a1.first.1038, %a1.first.1030
  %t1061 = icmp sgt i32 %a1.first.1038, %a1.last.1032
  %t1062 = or i1 %t1060, %t1061
  %t1063 = icmp slt i32 %t1059, %a1.first.1030
  %t1064 = or i1 %t1062, %t1063
  %t1065 = icmp sgt i32 %t1059, %a1.last.1032
  %t1066 = or i1 %t1064, %t1065
  %t1067 = icmp sle i32 %a1.first.1038, %t1059
  %t1068 = and i1 %t1066, %t1067
  br i1 %t1068, label %L1442, label %L1443, !prof !0
L1442:
  %t1069 = ptrtoint ptr @__exc.constraint_error to i64
  %t1070 = inttoptr i64 %t1069 to ptr
  store ptr %t1070, ptr @__current_exception  ; slice bound outside array
  %t1071 = load ptr, ptr @__pending_detail
  store ptr %t1071, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1433
L1443:
  %t1072 = sub i32 %a1.first.1038, %a1.first.1030
  %slice.data.1073 = getelementptr inbounds [1 x i8], ptr %a.data.1027, i32 %t1072  ; &A (slice'FIRST)
  %a1.first.addr.1075 = getelementptr inbounds i32, ptr %a.bounds.slot.1074, i32 0
  store i32 %a1.first.1038, ptr %a1.first.addr.1075
  %a1.last.addr.1076 = getelementptr inbounds i32, ptr %a.bounds.slot.1074, i32 1
  store i32 %t1059, ptr %a1.last.addr.1076
  %fat.data.1077 = insertvalue {ptr, ptr} undef, ptr %slice.data.1073, 0
  %fat.1078 = insertvalue {ptr, ptr} %fat.data.1077, ptr %a.bounds.slot.1074, 1
  %t1079 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.1078)
          to label %L1444 unwind label %L1434
L1444:
  store ptr %t1079, ptr %t1080
  store i32 1, ptr %t1019
  %t1082 = call ptr @__ada_master_current()
  store ptr %t1082, ptr %t1083
  br label %L1445
L1447:
  %t1084 = load ptr, ptr %t1083
  call void @__ada_master_unwind(ptr %t1084)
  br label %L1446
L1445:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t1024)
          to label %L1449 unwind label %L1448
L1449:
  call void @llvm.memcpy.p0.p0.i64(ptr %t1024, ptr %t1079, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t1024)
          to label %L1450 unwind label %L1448
L1450:
  br label %L1451
L1448:
  %t1085 = landingpad { ptr, i32 }
          cleanup
  br label %L1447
L1446:
  store i8 1, ptr @__finalize_failed
  br label %L1451
L1451:
  %t1086 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1087 = icmp ne i8 %t1086, 0
  br i1 %t1087, label %L1452, label %L1453, !prof !0
L1452:
  %t1088 = ptrtoint ptr @__exc.program_error to i64
  %t1089 = inttoptr i64 %t1088 to ptr
  store ptr %t1089, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t1090 = load ptr, ptr @__pending_detail
  store ptr %t1090, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1433
L1453:
  br label %L1454
L1434:
  %t1091 = landingpad { ptr, i32 }
          cleanup
  br label %L1433
L1432:
  %t1092 = call i64 @__ada_current_exception()
  %t1093 = load ptr, ptr @__reported_detail
  %t1094 = call ptr @__ada_master_current()
  store ptr %t1094, ptr %t1095
  br label %L1455
L1457:
  %t1096 = load ptr, ptr %t1095
  call void @__ada_master_unwind(ptr %t1096)
  br label %L1456
L1455:
  br label %L1459
L1459:
  %t1097 = load i32, ptr %t1019
  switch i32 %t1097, label %L1460 [ i32 1, label %L1461 ]
L1461:
  store i32 0, ptr %t1019
  %t1098 = load ptr, ptr %t1080
  %t1099 = icmp ne ptr %t1098, null
  br i1 %t1099, label %L1462, label %L1459
L1462:
  store ptr null, ptr %t1080
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t1098)
          to label %L1463 unwind label %L1458
L1463:
  br label %L1459
L1458:
  %t1100 = landingpad { ptr, i32 }
          cleanup
  br label %L1457
L1456:
  store i8 1, ptr @__finalize_failed
  br label %L1459
L1460:
  %t1101 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1102 = icmp ne i8 %t1101, 0
  br i1 %t1102, label %L1464, label %L1465, !prof !0
L1464:
  %t1103 = ptrtoint ptr @__exc.program_error to i64
  %t1104 = inttoptr i64 %t1103 to ptr
  store ptr %t1104, ptr @__current_exception  ; a Finalize propagated an exception
  %t1105 = load ptr, ptr @__pending_detail
  store ptr %t1105, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1333
L1465:
  store ptr %t1093, ptr @__pending_detail  ; its message goes on too
  %t1106 = inttoptr i64 %t1092 to ptr
  store ptr %t1106, ptr @__current_exception  ; propagates after finalization
  %t1107 = load ptr, ptr @__pending_detail
  store ptr %t1107, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1333
L1454:
  %t1108 = call ptr @__ada_master_current()
  store ptr %t1108, ptr %t1109
  br label %L1466
L1468:
  %t1110 = load ptr, ptr %t1109
  call void @__ada_master_unwind(ptr %t1110)
  br label %L1467
L1466:
  br label %L1470
L1470:
  %t1111 = load i32, ptr %t1019
  switch i32 %t1111, label %L1471 [ i32 1, label %L1472 ]
L1472:
  store i32 0, ptr %t1019
  %t1112 = load ptr, ptr %t1080
  %t1113 = icmp ne ptr %t1112, null
  br i1 %t1113, label %L1473, label %L1470
L1473:
  store ptr null, ptr %t1080
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t1112)
          to label %L1474 unwind label %L1469
L1474:
  br label %L1470
L1469:
  %t1114 = landingpad { ptr, i32 }
          cleanup
  br label %L1468
L1467:
  store i8 1, ptr @__finalize_failed
  br label %L1470
L1471:
  %t1115 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1116 = icmp ne i8 %t1115, 0
  br i1 %t1116, label %L1475, label %L1476, !prof !0
L1475:
  %t1117 = ptrtoint ptr @__exc.program_error to i64
  %t1118 = inttoptr i64 %t1117 to ptr
  store ptr %t1118, ptr @__current_exception  ; a Finalize propagated an exception
  %t1119 = load ptr, ptr @__pending_detail
  store ptr %t1119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1333
L1476:
  br label %L1335
  ; -- END IF
L1335:
  br label %L1477
L1334:
  %t1120 = landingpad { ptr, i32 }
          cleanup
  br label %L1333
L1332:
  br label %L1085  ; reraise into the enclosing frame
L1477:
  ; [sparrow-valkey.adb:132:10]
  ; IF statement
  ; -- evaluate condition
  %t1121 = load i32, ptr %port_from_s12496
  %t1122 = add i32 0, 0
  %t1123 = icmp ne i32 %t1121, %t1122
  %t1124 = zext i1 %t1123 to i8
  %t1125 = icmp ne i8 %t1124, 0
  br i1 %t1125, label %L1479, label %L1480  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1479:
  ; [sparrow-valkey.adb:133:13]
  ; ASSIGN .Port :=
  %t1127 = getelementptr i8, ptr %result_s12472, i64 24  ; field
  ; apply Port_Number (type conversion)
  ; apply Whole (function)
  ; apply Host_Port (symbol)
  %t1128 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.1129 = load {ptr, ptr}, ptr %t1128
  %a.data.1130 = extractvalue {ptr, ptr} %fat.1129, 0
  %a.bounds.1131 = extractvalue {ptr, ptr} %fat.1129, 1
  %a1.first.addr.1132 = getelementptr inbounds i32, ptr %a.bounds.1131, i32 0
  %a1.first.1133 = load i32, ptr %a1.first.addr.1132
  %a1.last.addr.1134 = getelementptr inbounds i32, ptr %a.bounds.1131, i32 1
  %a1.last.1135 = load i32, ptr %a1.last.addr.1134
  %t1136 = load i32, ptr %port_from_s12496
  %t1137 = add i32 0, 1
  %t1139 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1136, i32 %t1137)
  %t1140 = extractvalue {i32, i1} %t1139, 0
  %t1141 = extractvalue {i32, i1} %t1139, 1
  br i1 %t1141, label %L1481, label %L1482, !prof !0
L1481:
  %t1142 = ptrtoint ptr @__exc.constraint_error to i64
  %t1143 = inttoptr i64 %t1142 to ptr
  store ptr %t1143, ptr @__current_exception  ; arithmetic overflow
  %t1144 = load ptr, ptr @__pending_detail
  store ptr %t1144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1482:
  %t1146 = load ptr, ptr %host_port__renamed_addr_s12494  ; renamed address
  %fat.1147 = load {ptr, ptr}, ptr %t1146
  %a.bounds.1148 = extractvalue {ptr, ptr} %fat.1147, 1
  %a1.last.addr.1149 = getelementptr inbounds i32, ptr %a.bounds.1148, i32 1
  %a1.last.1150 = load i32, ptr %a1.last.addr.1149
  %t1151 = icmp slt i32 %t1140, %a1.first.1133
  %t1152 = icmp sgt i32 %t1140, %a1.last.1135
  %t1153 = or i1 %t1151, %t1152
  %t1154 = icmp slt i32 %a1.last.1150, %a1.first.1133
  %t1155 = or i1 %t1153, %t1154
  %t1156 = icmp sgt i32 %a1.last.1150, %a1.last.1135
  %t1157 = or i1 %t1155, %t1156
  %t1158 = icmp sle i32 %t1140, %a1.last.1150
  %t1159 = and i1 %t1157, %t1158
  br i1 %t1159, label %L1483, label %L1484, !prof !0
L1483:
  %t1160 = ptrtoint ptr @__exc.constraint_error to i64
  %t1161 = inttoptr i64 %t1160 to ptr
  store ptr %t1161, ptr @__current_exception  ; slice bound outside array
  %t1162 = load ptr, ptr @__pending_detail
  store ptr %t1162, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1484:
  %t1163 = sub i32 %t1140, %a1.first.1133
  %slice.data.1164 = getelementptr inbounds [1 x i8], ptr %a.data.1130, i32 %t1163  ; &A (slice'FIRST)
  %a1.first.addr.1166 = getelementptr inbounds i32, ptr %a.bounds.slot.1165, i32 0
  store i32 %t1140, ptr %a1.first.addr.1166
  %a1.last.addr.1167 = getelementptr inbounds i32, ptr %a.bounds.slot.1165, i32 1
  store i32 %a1.last.1150, ptr %a1.last.addr.1167
  %fat.data.1168 = insertvalue {ptr, ptr} undef, ptr %slice.data.1164, 0
  %fat.1169 = insertvalue {ptr, ptr} %fat.data.1168, ptr %a.bounds.slot.1165, 1
  %t1170 = add i32 0, 65535
  %t1173 = icmp sge i32 %t1170, 0
  %t1174 = icmp sle i32 %t1170, 2147483647
  %t1175 = and i1 %t1173, %t1174
  br i1 %t1175, label %L1486, label %L1485, !prof !1
L1485:
  %t1176 = ptrtoint ptr @__exc.constraint_error to i64
  %t1177 = inttoptr i64 %t1176 to ptr
  store ptr %t1177, ptr @__current_exception  ; bound check
  %t1178 = load ptr, ptr @__pending_detail
  store ptr %t1178, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1486:
  %t1179 = invoke i32 @whole_s12480(ptr %__frame_base, {ptr, ptr} %fat.1169, i32 %t1170)
          to label %L1487 unwind label %L1086
L1487:
  %t1182 = icmp sge i32 %t1179, 0
  %t1183 = icmp sle i32 %t1179, 65535
  %t1184 = and i1 %t1182, %t1183
  br i1 %t1184, label %L1489, label %L1488, !prof !1
L1488:
  %t1185 = ptrtoint ptr @__exc.constraint_error to i64
  %t1186 = inttoptr i64 %t1185 to ptr
  store ptr %t1186, ptr @__current_exception  ; bound check
  %t1187 = load ptr, ptr @__pending_detail
  store ptr %t1187, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1489:
  store i32 %t1179, ptr %t1127  ; assignment
  br label %L1478
L1480:
  br label %L1478
  ; -- END IF
L1478:
  %ss.mark.held.1188 = load { ptr, i64, i64 }, ptr %ss.mark.675
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1188)  ; secondary stack master left
  ; [sparrow-valkey.adb:137:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t1190 = getelementptr i8, ptr %result_s12472, i64 0  ; field
  %t1191 = invoke i32 @sparrow__strings__length_s4131204560(ptr %t1190)
          to label %L1491 unwind label %L1086
L1491:
  %t1192 = add i32 0, 1
  %t1193 = add i32 0, 255
  %t1194 = icmp sge i32 %t1191, %t1192
  %t1195 = icmp sle i32 %t1191, %t1193
  %t1196 = and i1 %t1194, %t1195
  %t1197 = xor i1 %t1196, 1
  %t1198 = zext i1 %t1197 to i8
  %t1199 = icmp ne i8 %t1198, 0
  br label %Lorelse_check1494
Lorelse_check1494:
  br i1 %t1199, label %Lorelse_done1493, label %Lorelse_right1492
Lorelse_right1492:
  %t1201 = getelementptr i8, ptr %result_s12472, i64 24  ; field
  %t1202 = load i32, ptr %t1201  ; .Port
  %t1203 = add i32 0, 0
  %t1204 = icmp eq i32 %t1202, %t1203
  %t1205 = zext i1 %t1204 to i8
  %t1206 = icmp ne i8 %t1205, 0
  br label %Lorelse_merge1495
Lorelse_merge1495:
  br label %Lorelse_done1493
Lorelse_done1493:
  %t1207 = phi i1 [ true, %Lorelse_check1494 ], [ %t1206, %Lorelse_merge1495 ]
  %t1208 = zext i1 %t1207 to i8
  %t1209 = icmp ne i8 %t1208, 0
  br i1 %t1209, label %L1496, label %L1497  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1496:
  ; [sparrow-valkey.adb:138:10]
  ; RAISE constraint_error
  %t1210 = getelementptr [37 x i8], ptr @.str28, i64 0, i64 0
  store ptr %t1210, ptr @__pending_detail  ; the next raise's message
  %t1211 = ptrtoint ptr @__exc.constraint_error to i64
  %t1212 = inttoptr i64 %t1211 to ptr
  store ptr %t1212, ptr @__current_exception  ; raise statement
  %t1213 = load ptr, ptr @__pending_detail
  store ptr %t1213, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1497:
  br label %L1490
  ; -- END IF
L1490:
  ; [sparrow-valkey.adb:140:7]
  ; RETURN from Server_At
  %t1214 = invoke ptr @__ada_sec_stack_alloc(i64 109)  ; the result, built where it is returned
          to label %L1498 unwind label %L1086
L1498:
  call void @llvm.memcpy.p0.p0.i64(ptr %t1214, ptr %result_s12472, i64 109, i1 false)  ; record return copy
  %t1217 = call ptr @__ada_master_current()
  store ptr %t1217, ptr %t1218
  br label %L1499
L1501:
  %t1219 = load ptr, ptr %t1218
  call void @__ada_master_unwind(ptr %t1219)
  br label %L1500
L1499:
  br label %L1503
L1503:
  %t1220 = load i32, ptr %t5
  switch i32 %t1220, label %L1504 [ i32 1, label %L1505 ]
L1505:
  store i32 0, ptr %t5
  br label %L1503
L1500:
  store i8 1, ptr @__finalize_failed
  br label %L1503
L1504:
  %t1221 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1222 = icmp ne i8 %t1221, 0
  br i1 %t1222, label %L1506, label %L1507, !prof !0
L1506:
  %t1223 = ptrtoint ptr @__exc.program_error to i64
  %t1224 = inttoptr i64 %t1223 to ptr
  store ptr %t1224, ptr @__current_exception  ; a Finalize propagated an exception
  %t1225 = load ptr, ptr @__pending_detail
  store ptr %t1225, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1085
L1507:
  ret ptr %t1214
L1086:
  %t1226 = landingpad { ptr, i32 }
          cleanup
  br label %L1085
L1084:
  %t1227 = call i64 @__ada_current_exception()
  %t1228 = load ptr, ptr @__reported_detail
  %t1229 = call ptr @__ada_master_current()
  store ptr %t1229, ptr %t1230
  br label %L1509
L1511:
  %t1231 = load ptr, ptr %t1230
  call void @__ada_master_unwind(ptr %t1231)
  br label %L1510
L1509:
  br label %L1513
L1513:
  %t1232 = load i32, ptr %t5
  switch i32 %t1232, label %L1514 [ i32 1, label %L1515 ]
L1515:
  store i32 0, ptr %t5
  invoke void @sparrow__valkey__server.finalize(ptr %result_s12472)
          to label %L1516 unwind label %L1512
L1516:
  br label %L1513
L1512:
  %t1235 = landingpad { ptr, i32 }
          cleanup
  br label %L1511
L1510:
  store i8 1, ptr @__finalize_failed
  br label %L1513
L1514:
  %t1236 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1237 = icmp ne i8 %t1236, 0
  br i1 %t1237, label %L1517, label %L1518, !prof !0
L1517:
  br label %L1519
L1519:
  %t1238 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t1238)  ; a Finalize propagated an exception
  unreachable
L1518:
  store ptr %t1228, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t1227)  ; propagates after finalization
  unreachable
L1508:
  %t1239 = call ptr @__ada_master_current()
  store ptr %t1239, ptr %t1240
  br label %L1520
L1522:
  %t1241 = load ptr, ptr %t1240
  call void @__ada_master_unwind(ptr %t1241)
  br label %L1521
L1520:
  br label %L1524
L1524:
  %t1242 = load i32, ptr %t5
  switch i32 %t1242, label %L1525 [ i32 1, label %L1526 ]
L1526:
  store i32 0, ptr %t5
  invoke void @sparrow__valkey__server.finalize(ptr %result_s12472)
          to label %L1527 unwind label %L1523
L1527:
  br label %L1524
L1523:
  %t1245 = landingpad { ptr, i32 }
          cleanup
  br label %L1522
L1521:
  store i8 1, ptr @__finalize_failed
  br label %L1524
L1525:
  %t1246 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1247 = icmp ne i8 %t1246, 0
  br i1 %t1247, label %L1528, label %L1529, !prof !0
L1528:
  br label %L1519  ; a Finalize propagated an exception
L1529:
  br label %L1519  ; missing return
}


; ============================================================
; FUNCTION Whole (nested)
  ; [sparrow-valkey.adb:38:7]
; ============================================================
define linkonce_odr i32 @whole_s12480(ptr %__parent_frame, {ptr, ptr} %p0, i32 %p1) {
entry:
  %text_s12481 = alloca {ptr, ptr}
  %limit_s12482 = alloca i32
  %value_s12483 = alloca i32
  %digit__component_s12484 = alloca ptr  ; the component this iteration names
  %t31 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12481
  store i32 %p1, ptr %limit_s12482
  ; [sparrow-valkey.adb:39:10]
  ; VAR Value : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %value_s12483
  ; [sparrow-valkey.adb:41:10]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %text_s12481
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
  %t19 = add i32 0, 1
  %t20 = add i32 0, 5
  %t21 = sext i32 %t19 to i64
  %t22 = sext i32 %t20 to i64
  %t23 = icmp sge i64 %t18, %t21
  %t24 = icmp sle i64 %t18, %t22
  %t25 = and i1 %t23, %t24
  %t26 = xor i1 %t25, 1
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L1533, label %L1534  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1533:
  ; [sparrow-valkey.adb:42:13]
  ; RAISE constraint_error
  %t29 = getelementptr [31 x i8], ptr @.str29, i64 0, i64 0
  store ptr %t29, ptr @__pending_detail  ; the next raise's message
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; raise statement
  unreachable
L1534:
  br label %L1532
  ; -- END IF
L1532:
  ; [sparrow-valkey.adb:44:10]
  ; FOR Digit OF  ... LOOP
  ; -- where the component Digit names lives
  ; -- the array, evaluated once
  %t32 = load {ptr, ptr}, ptr %text_s12481
  %a.data = extractvalue {ptr, ptr} %t32, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %t32, 1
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
  %Digit.last = sub i64 %t44, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Digit.none = icmp sle i64 %t44, 0
  br i1 %Digit.none, label %L1538, label %L1535, !prof !5  ; -> loop.exit / loop.init
L1535:
  store i64 0, ptr %t31
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1536
L1536:
  %t49 = load i64, ptr %t31
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t49  ; &A (I)
  store ptr %a.elt.addr, ptr %digit__component_s12484  ; the component this iteration names
  ; [sparrow-valkey.adb:45:13]
  ; IF statement
  ; -- evaluate condition
  %t52 = load ptr, ptr %digit__component_s12484  ; renamed address
  %t51 = load i8, ptr %t52
  %t53 = add i8 0, 48
  %t54 = add i8 0, 57
  %t55 = zext i8 %t51 to i32
  %t56 = zext i8 %t53 to i32
  %t57 = zext i8 %t54 to i32
  %t58 = icmp sge i32 %t55, %t56
  %t59 = icmp sle i32 %t55, %t57
  %t60 = and i1 %t58, %t59
  %t61 = xor i1 %t60, 1
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L1540, label %L1541  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1540:
  ; [sparrow-valkey.adb:46:16]
  ; RAISE constraint_error
  %t64 = getelementptr [31 x i8], ptr @.str30, i64 0, i64 0
  store ptr %t64, ptr @__pending_detail  ; the next raise's message
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t65)  ; raise statement
  unreachable
L1541:
  br label %L1539
  ; -- END IF
L1539:
  ; [sparrow-valkey.adb:48:13]
  ; ASSIGN Value :=
  %t66 = load i32, ptr %value_s12483
  %t67 = add i32 0, 10
  %t69 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t66, i32 %t67)
  %t70 = extractvalue {i32, i1} %t69, 0
  %t71 = extractvalue {i32, i1} %t69, 1
  br i1 %t71, label %L1542, label %L1543, !prof !0
L1542:
  br label %L1544
L1544:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t72)  ; arithmetic overflow
  unreachable
L1543:
  %t75 = load ptr, ptr %digit__component_s12484  ; renamed address
  %t74 = load i8, ptr %t75
  %t76 = zext i8 %t74 to i32
  %t78 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t76)
  %t79 = extractvalue {i32, i1} %t78, 0
  %t80 = extractvalue {i32, i1} %t78, 1
  br i1 %t80, label %L1545, label %L1546, !prof !0
L1545:
  br label %L1544  ; arithmetic overflow
L1546:
  %t82 = add i8 0, 48
  %t83 = zext i8 %t82 to i32
  %t85 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t79, i32 %t83)
  %t86 = extractvalue {i32, i1} %t85, 0
  %t87 = extractvalue {i32, i1} %t85, 1
  br i1 %t87, label %L1547, label %L1548, !prof !0
L1547:
  br label %L1544  ; arithmetic overflow
L1548:
  %t91 = icmp sge i32 %t86, 0
  %t92 = icmp sle i32 %t86, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L1550, label %L1549, !prof !1
L1549:
  br label %L1544  ; bound check
L1550:
  store i32 %t86, ptr %value_s12483  ; assignment
  br label %L1537
L1537:
  %t94 = icmp eq i64 %t49, %Digit.last
  br i1 %t94, label %L1538, label %L1551  ; -> loop.exit / loop.inc
L1551:
  %t95 = add nsw i64 %t49, 1
  store i64 %t95, ptr %t31
  br label %L1536
L1538:
  ; [sparrow-valkey.adb:50:10]
  ; IF statement
  ; -- evaluate condition
  %t96 = load i32, ptr %value_s12483
  %t97 = load i32, ptr %limit_s12482
  %t98 = icmp sgt i32 %t96, %t97
  %t99 = zext i1 %t98 to i8
  %t100 = icmp ne i8 %t99, 0
  br i1 %t100, label %L1553, label %L1554  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1553:
  ; [sparrow-valkey.adb:51:13]
  ; RAISE constraint_error
  %t101 = getelementptr [40 x i8], ptr @.str31, i64 0, i64 0
  store ptr %t101, ptr @__pending_detail  ; the next raise's message
  %t102 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t102)  ; raise statement
  unreachable
L1554:
  br label %L1552
  ; -- END IF
L1552:
  ; [sparrow-valkey.adb:53:10]
  ; RETURN from Whole
  %t103 = load i32, ptr %value_s12483
  ret i32 %t103
}


; ============================================================
; FUNCTION Decoded (nested)
  ; [sparrow-valkey.adb:26:7]
; ============================================================
define linkonce_odr {ptr, ptr} @decoded_s12475(ptr %__parent_frame, {ptr, ptr} %p0) {
entry:
  %text_s12476 = alloca {ptr, ptr}
  %into_s12477 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12478 = alloca i32
  %valid_s12479 = alloca i8, align 4
  %t53 = alloca i32  ; copy-in/copy-out temp
  %t56 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.99 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1556, label %L1555, !prof !1  ; stack extent probe
L1555:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1556
L1556:
  store {ptr, ptr} %p0, ptr %text_s12476
  ; [sparrow-valkey.adb:27:10]
  ; VAR Into : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %text_s12476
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
  %t19 = trunc i64 %t17 to i32
  %t22 = icmp slt i32 1, 1
  %t23 = icmp sgt i32 %t19, 2147483647
  %t24 = or i1 %t22, %t23
  %t25 = icmp sle i32 1, %t19
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L1557, label %L1558, !prof !0
L1557:
  br label %L1559
L1559:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L1558:
  %t29 = trunc i64 %t17 to i32
  %t30 = sext i32 1 to i64
  %t31 = sext i32 %t29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = mul i64 %t35, 1
  %t37 = icmp ugt i64 %t36, 2147483647
  br i1 %t37, label %L1560, label %L1561, !prof !0
L1560:
  br label %L1562
L1562:
  %t38 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t38)  ; array object size exceeds INTEGER range
  unreachable
L1561:
  %stack.now.39 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.40 = ptrtoint ptr %stack.now.39 to i64
  %frame.reaches = sub i64 %stack.now.addr.40, %t36  ; where this frame reaches
  %stack.floor.42 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.43 = icmp ugt i64 %frame.reaches, %stack.floor.42
  br i1 %stack.fits.43, label %L1564, label %L1563, !prof !1  ; stack extent probe
L1563:
  call void @__ada_stack_check(i64 %t36)  ; storage exhaustion check
  br label %L1564
L1564:
  %t44 = alloca i8, i64 %t36, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t44)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t29, ptr %a1.last.addr.47
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %into_s12477
  ; [sparrow-valkey.adb:28:10]
  ; VAR Last : i32
  ; [sparrow-valkey.adb:29:10]
  ; VAR Valid : i8
  ; [sparrow-valkey.adb:31:10]
  ; CALL Percent_Decode
  ; apply Percent_Decode (procedure)
  %t50 = load {ptr, ptr}, ptr %text_s12476
  %t54 = load i32, ptr %last_s12478
  store i32 %t54, ptr %t53  ; copy-in
  %t57 = load i8, ptr %valid_s12479
  store i8 %t57, ptr %t56  ; copy-in
  call void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr} %t50, ptr %into_s12477, ptr %t53, ptr %t56, i8 0)
  %t59 = load i32, ptr %t53  ; copy-out
  %t62 = icmp sge i32 %t59, 0
  %t63 = icmp sle i32 %t59, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L1566, label %L1565, !prof !1
L1565:
  br label %L1559  ; bound check
L1566:
  store i32 %t59, ptr %last_s12478  ; OUT param copy-back
  %t65 = load i8, ptr %t56  ; copy-out
  %t68 = sext i8 %t65 to i32
  %t69 = icmp sge i32 %t68, 0
  %t70 = icmp sle i32 %t68, 1
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L1568, label %L1567, !prof !1
L1567:
  br label %L1559  ; bound check
L1568:
  store i8 %t65, ptr %valid_s12479  ; OUT param copy-back
  ; [sparrow-valkey.adb:32:10]
  ; IF statement
  ; -- evaluate condition
  %t72 = load i8, ptr %valid_s12479
  %t74 = icmp ne i8 %t72, 0
  %t75 = xor i1 %t74, 1
  %t73 = zext i1 %t75 to i8
  %t76 = icmp ne i8 %t73, 0
  br i1 %t76, label %L1570, label %L1571  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1570:
  ; [sparrow-valkey.adb:33:13]
  ; RAISE constraint_error
  %t77 = getelementptr [36 x i8], ptr @.str32, i64 0, i64 0
  store ptr %t77, ptr @__pending_detail  ; the next raise's message
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t78)  ; raise statement
  unreachable
L1571:
  br label %L1569
  ; -- END IF
L1569:
  ; [sparrow-valkey.adb:35:10]
  ; RETURN from Decoded
  ; apply Into (symbol)
  %t79 = load {ptr, ptr}, ptr %into_s12477
  %a.data = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = add i32 0, 1
  %t87 = load i32, ptr %last_s12478
  %t88 = icmp slt i32 %t86, %a1.first.83
  %t89 = icmp sgt i32 %t86, %a1.last.85
  %t90 = or i1 %t88, %t89
  %t91 = icmp slt i32 %t87, %a1.first.83
  %t92 = or i1 %t90, %t91
  %t93 = icmp sgt i32 %t87, %a1.last.85
  %t94 = or i1 %t92, %t93
  %t95 = icmp sle i32 %t86, %t87
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L1572, label %L1573, !prof !0
L1572:
  br label %L1559  ; slice bound outside array
L1573:
  %t97 = sub i32 %t86, %a1.first.83
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t97  ; &A (slice'FIRST)
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.slot.99, i32 0
  store i32 %t86, ptr %a1.first.addr.100
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.slot.99, i32 1
  store i32 %t87, ptr %a1.last.addr.101
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr %a.bounds.slot.99, 1
  %a.data.104 = extractvalue {ptr, ptr} %fat.103, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %fat.103, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t110 = sext i32 %a1.first.107 to i64
  %t111 = sext i32 %a1.last.109 to i64
  %t112 = sub i64 %t111, %t110
  %t113 = add i64 %t112, 1
  %t114 = icmp sgt i64 %t110, %t111
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = mul i64 %t115, 1
  %a.block.bytes = add i64 %t116, 8  ; bounds and elements together
  %a.bounds.118 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.119 = getelementptr i8, ptr %a.bounds.118, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.118, ptr %a.bounds.105, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.119, ptr %a.data.104, i64 %t116, i1 false)
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %a.data.119, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr %a.bounds.118, 1
  ret {ptr, ptr} %fat.121
}


; ============================================================
; FUNCTION Starts (nested)
  ; [sparrow-valkey.adb:23:7]
; ============================================================
define linkonce_odr i8 @starts_s12473(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %prefix_s12474 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t122 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1575, label %L1574, !prof !1  ; stack extent probe
L1574:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1575
L1575:
  %__frame.url_s12469 = getelementptr i8, ptr %__parent_frame, i64 16
  store {ptr, ptr} %p0, ptr %prefix_s12474
  ; [sparrow-valkey.adb:24:38]
  ; RETURN from Starts
  %t6 = load {ptr, ptr}, ptr %__frame.url_s12469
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
  %t19 = load {ptr, ptr}, ptr %prefix_s12474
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
  %t31 = icmp sge i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check1578
Landthen_check1578:
  br i1 %t33, label %Landthen_right1576, label %Landthen_done1577
Landthen_right1576:
  ; apply Url (symbol)
  %t34 = load {ptr, ptr}, ptr %__frame.url_s12469
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t42 = load {ptr, ptr}, ptr %__frame.url_s12469
  %a.bounds.43 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %t47 = load {ptr, ptr}, ptr %__frame.url_s12469
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %t52 = load {ptr, ptr}, ptr %prefix_s12474
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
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
  %t65 = sext i32 %a1.first.50 to i64
  %t66 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t65, i64 %t63)
  %t67 = extractvalue {i64, i1} %t66, 0
  %t68 = extractvalue {i64, i1} %t66, 1
  br i1 %t68, label %L1579, label %L1580, !prof !0
L1579:
  br label %L1581
L1581:
  %t69 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t69)  ; arithmetic overflow
  unreachable
L1580:
  %t70 = add i32 0, 1
  %t72 = sext i32 %t70 to i64
  %t73 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t67, i64 %t72)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L1582, label %L1583, !prof !0
L1582:
  br label %L1581  ; arithmetic overflow
L1583:
  %t76 = trunc i64 %t74 to i32
  %t77 = icmp slt i32 %a1.first.45, %a1.first.38
  %t78 = icmp sgt i32 %a1.first.45, %a1.last.40
  %t79 = or i1 %t77, %t78
  %t80 = icmp slt i32 %t76, %a1.first.38
  %t81 = or i1 %t79, %t80
  %t82 = icmp sgt i32 %t76, %a1.last.40
  %t83 = or i1 %t81, %t82
  %t84 = icmp sle i32 %a1.first.45, %t76
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L1584, label %L1585, !prof !0
L1584:
  br label %L1581  ; slice bound outside array
L1585:
  %t86 = sub i32 %a1.first.45, %a1.first.38
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t86  ; &A (slice'FIRST)
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.45, ptr %a1.first.addr.89
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t76, ptr %a1.last.addr.90
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t93 = load {ptr, ptr}, ptr %prefix_s12474
  %a.bounds.94 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = sext i32 %a1.first.96 to i64
  %t100 = sext i32 %a1.last.98 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %a.bounds.105 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t110 = sext i32 %a1.first.107 to i64
  %t111 = sext i32 %a1.last.109 to i64
  %t112 = sub i64 %t111, %t110
  %t113 = add i64 %t112, 1
  %t114 = icmp sgt i64 %t110, %t111
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = icmp eq i64 %t104, %t115
  %a.data.117 = extractvalue {ptr, ptr} %fat, 0
  %a.data.118 = extractvalue {ptr, ptr} %t93, 0
  %t119 = icmp eq i64 %t104, 0
  %t120 = icmp eq i64 %t115, 0
  %t121 = and i1 %t119, %t120
  store i1 %t116, ptr %t122
  br i1 %t116, label %L1586, label %L1587
L1586:
  %t123 = call i32 @memcmp (ptr %a.data.117, ptr %a.data.118, i64 %t104)
  %t124 = icmp eq i32 %t123, 0
  store i1 %t124, ptr %t122
  br label %L1587
L1587:
  %t125 = load i1, ptr %t122
  %t126 = or i1 %t121, %t125
  %t127 = zext i1 %t126 to i8
  %t128 = icmp ne i8 %t127, 0
  br label %Landthen_merge1588
Landthen_merge1588:
  br label %Landthen_done1577
Landthen_done1577:
  %t129 = phi i1 [ false, %Landthen_check1578 ], [ %t128, %Landthen_merge1588 ]
  %t130 = zext i1 %t129 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t130
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-valkey.adb:144:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__fail_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12501 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %name_s12502 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1590, label %L1589, !prof !1  ; stack extent probe
L1589:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1590
L1590:
  %this_s12500 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12501
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:145:7]
  ; CONST Name : {ptr, ptr}
  ; apply To_Str (function)
  %t8 = getelementptr i8, ptr %this_s12500, i64 438  ; field
  %t9 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t8)
  store {ptr, ptr} %t9, ptr %name_s12502  ; the object IS the result
  ; [sparrow-valkey.adb:147:7]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__valkey__close_s3557550934(ptr %this_s12500)
  ; [sparrow-valkey.adb:148:7]
  ; RAISE sparrow__valkey__connection_error
  ; apply To_String (function)
  %t11 = getelementptr [7 x i8], ptr @.str33, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  %t14 = load {ptr, ptr}, ptr %name_s12502
  %t15 = getelementptr [2 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd26, 1
  %t18 = load {ptr, ptr}, ptr %message_s12501
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %a.data.30 = extractvalue {ptr, ptr} %t14, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %fat.17, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.data.36 = extractvalue {ptr, ptr} %fat.17, 0
  %a.bounds.37 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %a.data.42 = extractvalue {ptr, ptr} %t18, 0
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = sext i32 %a1.first.27 to i64
  %t50 = sext i32 %a1.last.29 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = add i64 %t48, %t54
  %t56 = sext i32 %a1.first.33 to i64
  %t57 = sext i32 %a1.last.35 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = add i64 %t55, %t61
  %t63 = sext i32 %a1.first.39 to i64
  %t64 = sext i32 %a1.last.41 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = add i64 %t62, %t68
  %t70 = icmp eq i64 %t48, 0
  %t71 = select i1 %t70, i32 %a1.first.27, i32 %a1.first  ; result low (null-left → right's low)
  %t72 = icmp eq i64 %t55, 0
  %t73 = select i1 %t72, i32 %a1.first.33, i32 %t71  ; result low (null-left → right's low)
  %t74 = icmp eq i64 %t62, 0
  %t75 = select i1 %t74, i32 %a1.first.39, i32 %t73  ; result low (null-left → right's low)
  %t76 = sext i32 %t75 to i64
  %t77 = add i64 %t76, %t69
  %t78 = sub i64 %t77, 1  ; low + total_len - 1
  %t79 = sext i32 %a1.last.41 to i64
  %t80 = select i1 %t74, i64 %t79, i64 %t78  ; result high (null-left → right's high)
  %t81 = icmp ne i64 %t69, 0
  %t83 = sext i32 2147483647 to i64
  %t84 = icmp sgt i64 %t80, %t83
  %t85 = and i1 %t84, %t81  ; upper-bound check (non-null result)
  br i1 %t85, label %L1591, label %L1592, !prof !0
L1591:
  br label %L1593
L1593:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t86)  ; catenation result upper bound exceeds index subtype
  unreachable
L1592:
  %a.block.bytes = add i64 %t69, 8  ; bounds and elements together
  %a.bounds.88 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.89 = getelementptr i8, ptr %a.bounds.88, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.89, ptr %a.data, i64 %t48, i1 false)
  %t90 = getelementptr i8, ptr %a.data.89, i64 %t48
  call void @llvm.memcpy.p0.p0.i64(ptr %t90, ptr %a.data.30, i64 %t54, i1 false)
  %t91 = add i64 %t48, %t54  ; past operand 2
  %t92 = getelementptr i8, ptr %a.data.89, i64 %t91
  call void @llvm.memcpy.p0.p0.i64(ptr %t92, ptr %a.data.36, i64 %t61, i1 false)
  %t93 = add i64 %t91, %t61  ; past operand 3
  %t94 = getelementptr i8, ptr %a.data.89, i64 %t93
  call void @llvm.memcpy.p0.p0.i64(ptr %t94, ptr %a.data.42, i64 %t68, i1 false)
  %t95 = trunc i64 %t80 to i32
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  store i32 %t75, ptr %a1.first.addr.96
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  store i32 %t95, ptr %a1.last.addr.97
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %a.data.89, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr %a.bounds.88, 1
  %t100 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.99)
  call void @__ada_pend_message({ptr, ptr} %t100)
  %t101 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  call void @__ada_raise(i64 %t101)  ; raise statement
  unreachable
}


; ============================================================
; PROCEDURE Send_Output
  ; [sparrow-valkey.adb:152:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__send_output_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %sent_bytes_s12505 = alloca i32
  %ss.mark.9 = alloca { ptr, i64, i64 }
  %ss.mark.19 = alloca { ptr, i64, i64 }
  %ss.mark.21 = alloca { ptr, i64, i64 }
  %pending__renamed_addr_s12506 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t61 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.66 = alloca { ptr, i64, i64 }
  %count_s12508 = alloca i32
  %result_s12509 = alloca i8
  %t73 = alloca i32  ; copy-in/copy-out temp
  %t76 = alloca i8  ; copy-in/copy-out temp
  %t98 = alloca i1  ; membership choices
  %ss.mark.183 = alloca { ptr, i64, i64 }
  %count_s12510 = alloca i32
  %failure_s12511 = alloca [5 x i8], align 8  ; record type
  %t197 = alloca i32  ; copy-in/copy-out temp
  %t219 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1595, label %L1594, !prof !1  ; stack extent probe
L1594:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1595
L1595:
  %this_s12504 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:153:7]
  ; VAR Sent_Bytes : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %sent_bytes_s12505
  ; [sparrow-valkey.adb:155:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1596
  ; -- loop header (L1596)
L1596:
  %ss.mark.entry.10 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.10, ptr %ss.mark.9
  ; -- WHILE condition
  %t11 = load i32, ptr %sent_bytes_s12505
  %t13 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  %t14 = getelementptr i8, ptr %t13, i64 16  ; field
  %t15 = load i32, ptr %t14  ; .Length
  %t16 = icmp slt i32 %t11, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L1597, label %L1598  ; WHILE cond -> body/exit
  ; -- loop body (L1597)
L1597:
  %ss.mark.entry.20 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.20, ptr %ss.mark.19
  ; [sparrow-valkey.adb:156:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.22 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.22, ptr %ss.mark.21
  %t24 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  %t26 = load {ptr, ptr}, ptr %t25  ; .Data
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t33 = icmp eq ptr %a.data, null
  br i1 %t33, label %L1599, label %L1600, !prof !0
L1599:
  br label %L1601
L1601:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; access check (null dereference)
  unreachable
L1600:
  %t35 = load i32, ptr %sent_bytes_s12505
  %t36 = add i32 0, 1
  %t38 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t35, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L1602, label %L1603, !prof !0
L1602:
  br label %L1601  ; arithmetic overflow
L1603:
  %t42 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  %t43 = getelementptr i8, ptr %t42, i64 16  ; field
  %t44 = load i32, ptr %t43  ; .Length
  %t45 = icmp slt i32 %t39, %a1.first
  %t46 = icmp sgt i32 %t39, %a1.last
  %t47 = or i1 %t45, %t46
  %t48 = icmp slt i32 %t44, %a1.first
  %t49 = or i1 %t47, %t48
  %t50 = icmp sgt i32 %t44, %a1.last
  %t51 = or i1 %t49, %t50
  %t52 = icmp sle i32 %t39, %t44
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L1604, label %L1605, !prof !0
L1604:
  br label %L1601  ; slice bound outside array
L1605:
  %t54 = sub i32 %t39, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t54  ; &A (slice'FIRST)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t39, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t44, ptr %a1.last.addr.58
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t61
  store ptr %t61, ptr %pending__renamed_addr_s12506
  ; [sparrow-valkey.adb:159:13]
  ; IF statement
  ; -- evaluate condition
  %t63 = getelementptr i8, ptr %this_s12504, i64 12  ; field
  %t64 = load i8, ptr %t63  ; .Use_Tls
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L1607, label %L1608  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1607:
  ; [sparrow-valkey.adb:160:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.67 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.67, ptr %ss.mark.66
  ; [sparrow-valkey.adb:161:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:162:19]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:164:19]
  ; CALL Send
  ; apply Send (procedure)
  %t69 = getelementptr i8, ptr %this_s12504, i64 226  ; field
  %t70 = load ptr, ptr %pending__renamed_addr_s12506  ; renamed address
  %fat.71 = load {ptr, ptr}, ptr %t70
  %t74 = load i32, ptr %count_s12508
  store i32 %t74, ptr %t73  ; copy-in
  %t77 = load i8, ptr %result_s12509
  store i8 %t77, ptr %t76  ; copy-in
  call void @sparrow__tls__send_s4091191834(ptr %t69, {ptr, ptr} %fat.71, ptr %t73, ptr %t76)
  %t78 = load i32, ptr %t73  ; copy-out
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L1610, label %L1609, !prof !1
L1609:
  br label %L1601  ; bound check
L1610:
  store i32 %t78, ptr %count_s12508  ; OUT param copy-back
  %t84 = load i8, ptr %t76  ; copy-out
  %t87 = sext i8 %t84 to i32
  %t88 = icmp sge i32 %t87, 0
  %t89 = icmp sle i32 %t87, 4
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L1612, label %L1611, !prof !1
L1611:
  br label %L1601  ; bound check
L1612:
  store i8 %t84, ptr %result_s12509  ; OUT param copy-back
  ; [sparrow-valkey.adb:165:19]
  ; IF statement
  ; -- evaluate condition
  %t91 = load i8, ptr %result_s12509
  %t93 = icmp ne i8 %t91, 0
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L1614, label %L1615  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1614:
  ; [sparrow-valkey.adb:166:22]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:166:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t97 = load i8, ptr %result_s12509
  store i1 true, ptr %t98
  %t100 = icmp eq i8 %t97, 1
  %t101 = xor i1 %t100, 1
  %t102 = load i1, ptr %t98
  %t103 = and i1 %t102, %t101
  store i1 %t103, ptr %t98
  %t104 = load i1, ptr %t98
  br i1 %t104, label %L1618, label %L1617  ; try the next choice while none has matched
L1618:
  %t106 = icmp eq i8 %t97, 2
  %t107 = xor i1 %t106, 1
  %t108 = load i1, ptr %t98
  %t109 = and i1 %t108, %t107
  store i1 %t109, ptr %t98
  br label %L1617
L1617:
  %t110 = load i1, ptr %t98
  %t111 = xor i1 %t110, 1
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br i1 %t113, label %L1619, label %L1620  ; IF expression condition
L1619:
  %t114 = getelementptr [17 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd27, 1
  br label %L1621
L1621:
  br label %L1616
L1620:
  %t117 = getelementptr [16 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd28, 1
  ; apply Last_Failure (function)
  %t121 = getelementptr i8, ptr %this_s12504, i64 226  ; field
  %t122 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t121)
  %a.bounds.123 = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %a.data.128 = extractvalue {ptr, ptr} %fat.119, 0
  %a.bounds.129 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %a.data.134 = extractvalue {ptr, ptr} %t122, 0
  %t135 = sext i32 %a1.first.125 to i64
  %t136 = sext i32 %a1.last.127 to i64
  %t137 = sub i64 %t136, %t135
  %t138 = add i64 %t137, 1
  %t139 = icmp sgt i64 %t135, %t136
  %t140 = select i1 %t139, i64 0, i64 %t138
  %t141 = sext i32 %a1.first.131 to i64
  %t142 = sext i32 %a1.last.133 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = add i64 %t140, %t146
  %t148 = icmp eq i64 %t140, 0
  %t149 = select i1 %t148, i32 %a1.first.131, i32 %a1.first.125  ; result low (null-left → right's low)
  %t150 = sext i32 %t149 to i64
  %t151 = add i64 %t150, %t147
  %t152 = sub i64 %t151, 1  ; low + total_len - 1
  %t153 = sext i32 %a1.last.133 to i64
  %t154 = select i1 %t148, i64 %t153, i64 %t152  ; result high (null-left → right's high)
  %t155 = icmp ne i64 %t147, 0
  %t157 = sext i32 2147483647 to i64
  %t158 = icmp sgt i64 %t154, %t157
  %t159 = and i1 %t158, %t155  ; upper-bound check (non-null result)
  br i1 %t159, label %L1622, label %L1623, !prof !0
L1622:
  br label %L1601  ; catenation result upper bound exceeds index subtype
L1623:
  %a.block.bytes = add i64 %t147, 8  ; bounds and elements together
  %a.bounds.161 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.162 = getelementptr i8, ptr %a.bounds.161, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.162, ptr %a.data.128, i64 %t140, i1 false)
  %t163 = getelementptr i8, ptr %a.data.162, i64 %t140
  call void @llvm.memcpy.p0.p0.i64(ptr %t163, ptr %a.data.134, i64 %t146, i1 false)
  %t164 = trunc i64 %t154 to i32
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  store i32 %t149, ptr %a1.first.addr.165
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  store i32 %t164, ptr %a1.last.addr.166
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %a.data.162, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr %a.bounds.161, 1
  br label %L1624
L1624:
  br label %L1616
L1616:
  %t169 = phi {ptr, ptr} [ %fat.116, %L1621 ], [ %fat.168, %L1624 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12504, {ptr, ptr} %t169)
  br label %L1613
L1615:
  br label %L1613
  ; -- END IF
L1613:
  ; [sparrow-valkey.adb:169:19]
  ; ASSIGN Sent_Bytes :=
  %t170 = load i32, ptr %sent_bytes_s12505
  %t171 = load i32, ptr %count_s12508
  %t173 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t170, i32 %t171)
  %t174 = extractvalue {i32, i1} %t173, 0
  %t175 = extractvalue {i32, i1} %t173, 1
  br i1 %t175, label %L1625, label %L1626, !prof !0
L1625:
  br label %L1601  ; arithmetic overflow
L1626:
  %t179 = icmp sge i32 %t174, 0
  %t180 = icmp sle i32 %t174, 2147483647
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L1628, label %L1627, !prof !1
L1627:
  br label %L1601  ; bound check
L1628:
  store i32 %t174, ptr %sent_bytes_s12505  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.66
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L1606
L1608:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:172:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.184 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.184, ptr %ss.mark.183
  ; [sparrow-valkey.adb:173:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:174:19]
  ; VAR Failure : ptr
  %t185 = getelementptr i8, ptr %failure_s12511, i64 0
  call void @llvm.memset.p0.i64(ptr %t185, i8 0, i64 5, i1 false)  ; cleared
  %t186 = getelementptr i8, ptr %failure_s12511, i64 0
  %t188 = getelementptr i8, ptr %t186, i64 0  ; Kind default
  store i8 0, ptr %t188
  %t189 = add i32 0, 0
  %t190 = getelementptr i8, ptr %t186, i64 1  ; Code default
  store i32 %t189, ptr %t190
  ; [sparrow-valkey.adb:176:19]
  ; CALL Send
  ; apply Send (procedure)
  %t192 = getelementptr i8, ptr %this_s12504, i64 4  ; field
  %t193 = load i64, ptr %t192  ; .Socket
  %t194 = load ptr, ptr %pending__renamed_addr_s12506  ; renamed address
  %fat.195 = load {ptr, ptr}, ptr %t194
  %t198 = load i32, ptr %count_s12510
  store i32 %t198, ptr %t197  ; copy-in
  call void @sparrow__io__sockets__send_s3252951851(i64 %t193, {ptr, ptr} %fat.195, ptr %t197, ptr %failure_s12511)
  %t200 = load i32, ptr %t197  ; copy-out
  store i32 %t200, ptr %count_s12510  ; OUT param copy-back
  ; [sparrow-valkey.adb:177:19]
  ; IF statement
  ; -- evaluate condition
  %t201 = load i32, ptr %count_s12510
  %t202 = add i32 0, 0
  %t203 = icmp slt i32 %t201, %t202
  %t204 = zext i1 %t203 to i8
  %t205 = icmp ne i8 %t204, 0
  br i1 %t205, label %L1630, label %L1631  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1630:
  ; [sparrow-valkey.adb:178:22]
  ; IF statement
  ; -- evaluate condition
  %t207 = getelementptr i8, ptr %failure_s12511, i64 0  ; field
  %t208 = load i8, ptr %t207  ; .Kind
  %t210 = icmp eq i8 %t208, 2
  %t211 = zext i1 %t210 to i8
  %t212 = icmp ne i8 %t211, 0
  br i1 %t212, label %L1633, label %L1634  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1633:
  ; [sparrow-valkey.adb:179:25]
  ; ASSIGN Count :=
  %t213 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t213, ptr %count_s12510  ; assignment
  br label %L1632
L1634:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:181:25]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:181:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t217 = getelementptr i8, ptr %failure_s12511, i64 0  ; field
  %t218 = load i8, ptr %t217  ; .Kind
  store i1 true, ptr %t219
  %t221 = icmp eq i8 %t218, 1
  %t222 = xor i1 %t221, 1
  %t223 = load i1, ptr %t219
  %t224 = and i1 %t223, %t222
  store i1 %t224, ptr %t219
  %t225 = load i1, ptr %t219
  br i1 %t225, label %L1637, label %L1636  ; try the next choice while none has matched
L1637:
  %t227 = icmp eq i8 %t218, 5
  %t228 = xor i1 %t227, 1
  %t229 = load i1, ptr %t219
  %t230 = and i1 %t229, %t228
  store i1 %t230, ptr %t219
  br label %L1636
L1636:
  %t231 = load i1, ptr %t219
  %t232 = xor i1 %t231, 1
  %t233 = zext i1 %t232 to i8
  %t234 = icmp ne i8 %t233, 0
  br i1 %t234, label %L1638, label %L1639  ; IF expression condition
L1638:
  %t235 = getelementptr [17 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.236 = insertvalue {ptr, ptr} undef, ptr %t235, 0
  %fat.237 = insertvalue {ptr, ptr} %fat.data.236, ptr @.bnd29, 1
  br label %L1640
L1640:
  br label %L1635
L1639:
  %t238 = getelementptr [16 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.239 = insertvalue {ptr, ptr} undef, ptr %t238, 0
  %fat.240 = insertvalue {ptr, ptr} %fat.data.239, ptr @.bnd30, 1
  ; apply Message (function)
  %t242 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12511)
  %a.bounds.243 = extractvalue {ptr, ptr} %fat.240, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %a.data.248 = extractvalue {ptr, ptr} %fat.240, 0
  %a.bounds.249 = extractvalue {ptr, ptr} %t242, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %a.data.254 = extractvalue {ptr, ptr} %t242, 0
  %t255 = sext i32 %a1.first.245 to i64
  %t256 = sext i32 %a1.last.247 to i64
  %t257 = sub i64 %t256, %t255
  %t258 = add i64 %t257, 1
  %t259 = icmp sgt i64 %t255, %t256
  %t260 = select i1 %t259, i64 0, i64 %t258
  %t261 = sext i32 %a1.first.251 to i64
  %t262 = sext i32 %a1.last.253 to i64
  %t263 = sub i64 %t262, %t261
  %t264 = add i64 %t263, 1
  %t265 = icmp sgt i64 %t261, %t262
  %t266 = select i1 %t265, i64 0, i64 %t264
  %t267 = add i64 %t260, %t266
  %t268 = icmp eq i64 %t260, 0
  %t269 = select i1 %t268, i32 %a1.first.251, i32 %a1.first.245  ; result low (null-left → right's low)
  %t270 = sext i32 %t269 to i64
  %t271 = add i64 %t270, %t267
  %t272 = sub i64 %t271, 1  ; low + total_len - 1
  %t273 = sext i32 %a1.last.253 to i64
  %t274 = select i1 %t268, i64 %t273, i64 %t272  ; result high (null-left → right's high)
  %t275 = icmp ne i64 %t267, 0
  %t277 = sext i32 2147483647 to i64
  %t278 = icmp sgt i64 %t274, %t277
  %t279 = and i1 %t278, %t275  ; upper-bound check (non-null result)
  br i1 %t279, label %L1641, label %L1642, !prof !0
L1641:
  br label %L1601  ; catenation result upper bound exceeds index subtype
L1642:
  %a.block.bytes.280 = add i64 %t267, 8  ; bounds and elements together
  %a.bounds.281 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.280)
  %a.data.282 = getelementptr i8, ptr %a.bounds.281, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.282, ptr %a.data.248, i64 %t260, i1 false)
  %t283 = getelementptr i8, ptr %a.data.282, i64 %t260
  call void @llvm.memcpy.p0.p0.i64(ptr %t283, ptr %a.data.254, i64 %t266, i1 false)
  %t284 = trunc i64 %t274 to i32
  %a1.first.addr.285 = getelementptr inbounds i32, ptr %a.bounds.281, i32 0
  store i32 %t269, ptr %a1.first.addr.285
  %a1.last.addr.286 = getelementptr inbounds i32, ptr %a.bounds.281, i32 1
  store i32 %t284, ptr %a1.last.addr.286
  %fat.data.287 = insertvalue {ptr, ptr} undef, ptr %a.data.282, 0
  %fat.288 = insertvalue {ptr, ptr} %fat.data.287, ptr %a.bounds.281, 1
  br label %L1643
L1643:
  br label %L1635
L1635:
  %t289 = phi {ptr, ptr} [ %fat.237, %L1640 ], [ %fat.288, %L1643 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12504, {ptr, ptr} %t289)
  br label %L1632
  ; -- END IF
L1632:
  br label %L1629
L1631:
  br label %L1629
  ; -- END IF
L1629:
  ; [sparrow-valkey.adb:185:19]
  ; ASSIGN Sent_Bytes :=
  %t290 = load i32, ptr %sent_bytes_s12505
  %t291 = load i32, ptr %count_s12510
  %t293 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t290, i32 %t291)
  %t294 = extractvalue {i32, i1} %t293, 0
  %t295 = extractvalue {i32, i1} %t293, 1
  br i1 %t295, label %L1644, label %L1645, !prof !0
L1644:
  br label %L1601  ; arithmetic overflow
L1645:
  %t299 = icmp sge i32 %t294, 0
  %t300 = icmp sle i32 %t294, 2147483647
  %t301 = and i1 %t299, %t300
  br i1 %t301, label %L1647, label %L1646, !prof !1
L1646:
  br label %L1601  ; bound check
L1647:
  store i32 %t294, ptr %sent_bytes_s12505  ; assignment
  %ss.mark.held.302 = load { ptr, i64, i64 }, ptr %ss.mark.183
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.302)  ; secondary stack master left
  br label %L1606
  ; -- END IF
L1606:
  %ss.mark.held.303 = load { ptr, i64, i64 }, ptr %ss.mark.21
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.303)  ; secondary stack master left
  %ss.mark.held.304 = load { ptr, i64, i64 }, ptr %ss.mark.19
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.304)  ; secondary stack master left
  %ss.mark.held.305 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.305)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L1596
  ; -- END LOOP (L1598)
L1598:
  %ss.mark.held.306 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.306)  ; secondary stack master left
  ; [sparrow-valkey.adb:190:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t308 = getelementptr i8, ptr %this_s12504, i64 462  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t308)
  %ss.mark.held.309 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.309)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Receive_More
  ; [sparrow-valkey.adb:194:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__receive_more_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.44 = alloca { ptr, i64, i64 }
  %ss.mark.46 = alloca { ptr, i64, i64 }
  %ss.mark.48 = alloca { ptr, i64, i64 }
  %room__renamed_addr_s12514 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t89 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.94 = alloca { ptr, i64, i64 }
  %count_s12516 = alloca i32
  %result_s12517 = alloca i8
  %t100 = alloca i32  ; copy-in/copy-out temp
  %t103 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.185 = alloca { ptr, i64, i64 }
  %count_s12518 = alloca i32
  %failure_s12519 = alloca [5 x i8], align 8  ; record type
  %t198 = alloca i32  ; copy-in/copy-out temp
  %t236 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1649, label %L1648, !prof !1  ; stack extent probe
L1648:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1649
L1649:
  %this_s12513 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:196:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t8 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t12 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t13 = getelementptr i8, ptr %t12, i64 16  ; field
  %t14 = load i32, ptr %t13  ; .Length
  %t16 = getelementptr i8, ptr %this_s12513, i64 534  ; field
  %t17 = load i32, ptr %t16  ; .Taken
  %t19 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t14, i32 %t17)
  %t20 = extractvalue {i32, i1} %t19, 0
  %t21 = extractvalue {i32, i1} %t19, 1
  br i1 %t21, label %L1650, label %L1651, !prof !0
L1650:
  br label %L1652
L1652:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; arithmetic overflow
  unreachable
L1651:
  %t23 = icmp sgt i32 16384, %t20
  %t9 = select i1 %t23, i32 16384, i32 %t20  ; 'MAX
  %t26 = icmp sge i32 %t9, 0
  %t27 = icmp sle i32 %t9, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L1654, label %L1653, !prof !1
L1653:
  br label %L1652  ; bound check
L1654:
  call void @sparrow__buffers__reserve_s2906297748(ptr %t8, i32 %t9)
  ; [sparrow-valkey.adb:197:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t30 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t31 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t30)
  %t33 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t34 = getelementptr i8, ptr %t33, i64 16  ; field
  %t35 = load i32, ptr %t34  ; .Length
  %t36 = icmp eq i32 %t31, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L1656, label %L1657  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1656:
  ; [sparrow-valkey.adb:198:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t40 = getelementptr [25 x i8], ptr @.str39, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd31, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat)
  br label %L1655
L1657:
  br label %L1655
  ; -- END IF
L1655:
  ; [sparrow-valkey.adb:200:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1658
  ; -- loop header (L1658)
L1658:
  %ss.mark.entry.45 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.45, ptr %ss.mark.44
  br label %L1659
  ; -- loop body (L1659)
L1659:
  %ss.mark.entry.47 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.47, ptr %ss.mark.46
  ; [sparrow-valkey.adb:201:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.49 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.49, ptr %ss.mark.48
  %t51 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t52 = getelementptr i8, ptr %t51, i64 0  ; field
  %t53 = load {ptr, ptr}, ptr %t52  ; .Data
  %a.data = extractvalue {ptr, ptr} %t53, 0
  %a.bounds = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t60 = icmp eq ptr %a.data, null
  br i1 %t60, label %L1661, label %L1662, !prof !0
L1661:
  br label %L1652  ; access check (null dereference)
L1662:
  %t62 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t63 = getelementptr i8, ptr %t62, i64 16  ; field
  %t64 = load i32, ptr %t63  ; .Length
  %t65 = add i32 0, 1
  %t67 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t64, i32 %t65)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L1663, label %L1664, !prof !0
L1663:
  br label %L1652  ; arithmetic overflow
L1664:
  ; apply Capacity (function)
  %t71 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t72 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t71)
  %t73 = icmp slt i32 %t68, %a1.first
  %t74 = icmp sgt i32 %t68, %a1.last
  %t75 = or i1 %t73, %t74
  %t76 = icmp slt i32 %t72, %a1.first
  %t77 = or i1 %t75, %t76
  %t78 = icmp sgt i32 %t72, %a1.last
  %t79 = or i1 %t77, %t78
  %t80 = icmp sle i32 %t68, %t72
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L1665, label %L1666, !prof !0
L1665:
  br label %L1652  ; slice bound outside array
L1666:
  %t82 = sub i32 %t68, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t82  ; &A (slice'FIRST)
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t68, ptr %a1.first.addr.85
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t72, ptr %a1.last.addr.86
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.88, ptr %t89
  store ptr %t89, ptr %room__renamed_addr_s12514
  ; [sparrow-valkey.adb:204:13]
  ; IF statement
  ; -- evaluate condition
  %t91 = getelementptr i8, ptr %this_s12513, i64 12  ; field
  %t92 = load i8, ptr %t91  ; .Use_Tls
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L1668, label %L1669  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1668:
  ; [sparrow-valkey.adb:205:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.95 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.95, ptr %ss.mark.94
  ; [sparrow-valkey.adb:206:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:207:19]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:209:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t97 = getelementptr i8, ptr %this_s12513, i64 226  ; field
  %t98 = load ptr, ptr %room__renamed_addr_s12514  ; renamed address
  %t101 = load i32, ptr %count_s12516
  store i32 %t101, ptr %t100  ; copy-in
  %t104 = load i8, ptr %result_s12517
  store i8 %t104, ptr %t103  ; copy-in
  call void @sparrow__tls__receive_s4091191834(ptr %t97, ptr %t98, ptr %t100, ptr %t103)
  %t105 = load i32, ptr %t100  ; copy-out
  %t108 = icmp sge i32 %t105, 0
  %t109 = icmp sle i32 %t105, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L1671, label %L1670, !prof !1
L1670:
  br label %L1652  ; bound check
L1671:
  store i32 %t105, ptr %count_s12516  ; OUT param copy-back
  %t111 = load i8, ptr %t103  ; copy-out
  %t114 = sext i8 %t111 to i32
  %t115 = icmp sge i32 %t114, 0
  %t116 = icmp sle i32 %t114, 4
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L1673, label %L1672, !prof !1
L1672:
  br label %L1652  ; bound check
L1673:
  store i8 %t111, ptr %result_s12517  ; OUT param copy-back
  ; [sparrow-valkey.adb:210:19]
  ; CASE statement
  ; -- evaluate selector expression
  %t118 = load i8, ptr %result_s12517
  ; -- dispatch 4 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t118, label %L1674 [ i8 0, label %L1675 i8 1, label %L1676 i8 2, label %L1676 i8 3, label %L1677 i8 4, label %L1678 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L1675)
L1675:
  ; [sparrow-valkey.adb:212:25]
  ; CALL Extend
  ; apply Extend (procedure)
  %t120 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t121 = load i32, ptr %count_s12516
  call void @sparrow__buffers__extend_s2906297748(ptr %t120, i32 %t121)
  ; [sparrow-valkey.adb:213:25]
  ; RETURN from Receive_More
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
  ; -- alternative #2 body (L1676)
L1676:
  ; [sparrow-valkey.adb:215:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t124 = getelementptr [29 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.125 = insertvalue {ptr, ptr} undef, ptr %t124, 0
  %fat.126 = insertvalue {ptr, ptr} %fat.data.125, ptr @.bnd32, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.126)
  br label %L1674
  ; -- alternative #3 body (L1677)
L1677:
  ; [sparrow-valkey.adb:217:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t128 = getelementptr [32 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %t128, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr @.bnd33, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.130)
  br label %L1674
  ; -- alternative #4 body (L1678)
L1678:
  ; [sparrow-valkey.adb:219:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t132 = getelementptr [18 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.133 = insertvalue {ptr, ptr} undef, ptr %t132, 0
  %fat.134 = insertvalue {ptr, ptr} %fat.data.133, ptr @.bnd34, 1
  ; apply Last_Failure (function)
  %t136 = getelementptr i8, ptr %this_s12513, i64 226  ; field
  %t137 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t136)
  %a.bounds.138 = extractvalue {ptr, ptr} %fat.134, 1
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  %a1.first.140 = load i32, ptr %a1.first.addr.139
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  %a1.last.142 = load i32, ptr %a1.last.addr.141
  %a.data.143 = extractvalue {ptr, ptr} %fat.134, 0
  %a.bounds.144 = extractvalue {ptr, ptr} %t137, 1
  %a1.first.addr.145 = getelementptr inbounds i32, ptr %a.bounds.144, i32 0
  %a1.first.146 = load i32, ptr %a1.first.addr.145
  %a1.last.addr.147 = getelementptr inbounds i32, ptr %a.bounds.144, i32 1
  %a1.last.148 = load i32, ptr %a1.last.addr.147
  %a.data.149 = extractvalue {ptr, ptr} %t137, 0
  %t150 = sext i32 %a1.first.140 to i64
  %t151 = sext i32 %a1.last.142 to i64
  %t152 = sub i64 %t151, %t150
  %t153 = add i64 %t152, 1
  %t154 = icmp sgt i64 %t150, %t151
  %t155 = select i1 %t154, i64 0, i64 %t153
  %t156 = sext i32 %a1.first.146 to i64
  %t157 = sext i32 %a1.last.148 to i64
  %t158 = sub i64 %t157, %t156
  %t159 = add i64 %t158, 1
  %t160 = icmp sgt i64 %t156, %t157
  %t161 = select i1 %t160, i64 0, i64 %t159
  %t162 = add i64 %t155, %t161
  %t163 = icmp eq i64 %t155, 0
  %t164 = select i1 %t163, i32 %a1.first.146, i32 %a1.first.140  ; result low (null-left → right's low)
  %t165 = sext i32 %t164 to i64
  %t166 = add i64 %t165, %t162
  %t167 = sub i64 %t166, 1  ; low + total_len - 1
  %t168 = sext i32 %a1.last.148 to i64
  %t169 = select i1 %t163, i64 %t168, i64 %t167  ; result high (null-left → right's high)
  %t170 = icmp ne i64 %t162, 0
  %t172 = sext i32 2147483647 to i64
  %t173 = icmp sgt i64 %t169, %t172
  %t174 = and i1 %t173, %t170  ; upper-bound check (non-null result)
  br i1 %t174, label %L1679, label %L1680, !prof !0
L1679:
  br label %L1652  ; catenation result upper bound exceeds index subtype
L1680:
  %a.block.bytes = add i64 %t162, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.143, i64 %t155, i1 false)
  %t178 = getelementptr i8, ptr %a.data.177, i64 %t155
  call void @llvm.memcpy.p0.p0.i64(ptr %t178, ptr %a.data.149, i64 %t161, i1 false)
  %t179 = trunc i64 %t169 to i32
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.176, i32 0
  store i32 %t164, ptr %a1.first.addr.180
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.176, i32 1
  store i32 %t179, ptr %a1.last.addr.181
  %fat.data.182 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.183 = insertvalue {ptr, ptr} %fat.data.182, ptr %a.bounds.176, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.183)
  br label %L1674
  ; -- END CASE (L1674)
L1674:
  %ss.mark.held.184 = load { ptr, i64, i64 }, ptr %ss.mark.94
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.184)  ; secondary stack master left
  br label %L1667
L1669:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:223:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.186 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.186, ptr %ss.mark.185
  ; [sparrow-valkey.adb:224:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:225:19]
  ; VAR Failure : ptr
  %t187 = getelementptr i8, ptr %failure_s12519, i64 0
  call void @llvm.memset.p0.i64(ptr %t187, i8 0, i64 5, i1 false)  ; cleared
  %t188 = getelementptr i8, ptr %failure_s12519, i64 0
  %t190 = getelementptr i8, ptr %t188, i64 0  ; Kind default
  store i8 0, ptr %t190
  %t191 = add i32 0, 0
  %t192 = getelementptr i8, ptr %t188, i64 1  ; Code default
  store i32 %t191, ptr %t192
  ; [sparrow-valkey.adb:227:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t194 = getelementptr i8, ptr %this_s12513, i64 4  ; field
  %t195 = load i64, ptr %t194  ; .Socket
  %t196 = load ptr, ptr %room__renamed_addr_s12514  ; renamed address
  %t199 = load i32, ptr %count_s12518
  store i32 %t199, ptr %t198  ; copy-in
  call void @sparrow__io__sockets__receive_s3252951851(i64 %t195, ptr %t196, ptr %t198, ptr %failure_s12519)
  %t201 = load i32, ptr %t198  ; copy-out
  store i32 %t201, ptr %count_s12518  ; OUT param copy-back
  ; [sparrow-valkey.adb:228:19]
  ; IF statement
  ; -- evaluate condition
  %t202 = load i32, ptr %count_s12518
  %t203 = add i32 0, 0
  %t204 = icmp sgt i32 %t202, %t203
  %t205 = zext i1 %t204 to i8
  %t206 = icmp ne i8 %t205, 0
  br i1 %t206, label %L1682, label %L1683  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1682:
  ; [sparrow-valkey.adb:229:22]
  ; CALL Extend
  ; apply Extend (procedure)
  %t208 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t209 = load i32, ptr %count_s12518
  %t212 = icmp sge i32 %t209, 0
  %t213 = icmp sle i32 %t209, 2147483647
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L1685, label %L1684, !prof !1
L1684:
  br label %L1652  ; bound check
L1685:
  call void @sparrow__buffers__extend_s2906297748(ptr %t208, i32 %t209)
  ; [sparrow-valkey.adb:230:22]
  ; RETURN from Receive_More
  %ss.mark.held.215 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.215)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:231:19]
L1683:
  %t216 = load i32, ptr %count_s12518
  %t217 = add i32 0, 0
  %t218 = icmp eq i32 %t216, %t217
  %t219 = zext i1 %t218 to i8
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L1686, label %L1687  ; ELSIF cond
L1686:
  ; [sparrow-valkey.adb:232:22]
  ; CALL Fail
  ; apply Fail (procedure)
  %t222 = getelementptr [32 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.223 = insertvalue {ptr, ptr} undef, ptr %t222, 0
  %fat.224 = insertvalue {ptr, ptr} %fat.data.223, ptr @.bnd35, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %fat.224)
  br label %L1681

  ; -- ELSIF #2
  ; [sparrow-valkey.adb:233:19]
L1687:
  %t226 = getelementptr i8, ptr %failure_s12519, i64 0  ; field
  %t227 = load i8, ptr %t226  ; .Kind
  %t229 = icmp ne i8 %t227, 2
  %t230 = zext i1 %t229 to i8
  %t231 = icmp ne i8 %t230, 0
  br i1 %t231, label %L1688, label %L1689  ; ELSIF cond
L1688:
  ; [sparrow-valkey.adb:234:22]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:234:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t234 = getelementptr i8, ptr %failure_s12519, i64 0  ; field
  %t235 = load i8, ptr %t234  ; .Kind
  store i1 true, ptr %t236
  %t238 = icmp eq i8 %t235, 1
  %t239 = xor i1 %t238, 1
  %t240 = load i1, ptr %t236
  %t241 = and i1 %t240, %t239
  store i1 %t241, ptr %t236
  %t242 = load i1, ptr %t236
  br i1 %t242, label %L1692, label %L1691  ; try the next choice while none has matched
L1692:
  %t244 = icmp eq i8 %t235, 5
  %t245 = xor i1 %t244, 1
  %t246 = load i1, ptr %t236
  %t247 = and i1 %t246, %t245
  store i1 %t247, ptr %t236
  br label %L1691
L1691:
  %t248 = load i1, ptr %t236
  %t249 = xor i1 %t248, 1
  %t250 = zext i1 %t249 to i8
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L1693, label %L1694  ; IF expression condition
L1693:
  %t252 = getelementptr [29 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.253 = insertvalue {ptr, ptr} undef, ptr %t252, 0
  %fat.254 = insertvalue {ptr, ptr} %fat.data.253, ptr @.bnd36, 1
  br label %L1695
L1695:
  br label %L1690
L1694:
  %t255 = getelementptr [18 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.256 = insertvalue {ptr, ptr} undef, ptr %t255, 0
  %fat.257 = insertvalue {ptr, ptr} %fat.data.256, ptr @.bnd37, 1
  ; apply Message (function)
  %t259 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12519)
  %a.bounds.260 = extractvalue {ptr, ptr} %fat.257, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %a.data.265 = extractvalue {ptr, ptr} %fat.257, 0
  %a.bounds.266 = extractvalue {ptr, ptr} %t259, 1
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.268 = load i32, ptr %a1.first.addr.267
  %a1.last.addr.269 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.270 = load i32, ptr %a1.last.addr.269
  %a.data.271 = extractvalue {ptr, ptr} %t259, 0
  %t272 = sext i32 %a1.first.262 to i64
  %t273 = sext i32 %a1.last.264 to i64
  %t274 = sub i64 %t273, %t272
  %t275 = add i64 %t274, 1
  %t276 = icmp sgt i64 %t272, %t273
  %t277 = select i1 %t276, i64 0, i64 %t275
  %t278 = sext i32 %a1.first.268 to i64
  %t279 = sext i32 %a1.last.270 to i64
  %t280 = sub i64 %t279, %t278
  %t281 = add i64 %t280, 1
  %t282 = icmp sgt i64 %t278, %t279
  %t283 = select i1 %t282, i64 0, i64 %t281
  %t284 = add i64 %t277, %t283
  %t285 = icmp eq i64 %t277, 0
  %t286 = select i1 %t285, i32 %a1.first.268, i32 %a1.first.262  ; result low (null-left → right's low)
  %t287 = sext i32 %t286 to i64
  %t288 = add i64 %t287, %t284
  %t289 = sub i64 %t288, 1  ; low + total_len - 1
  %t290 = sext i32 %a1.last.270 to i64
  %t291 = select i1 %t285, i64 %t290, i64 %t289  ; result high (null-left → right's high)
  %t292 = icmp ne i64 %t284, 0
  %t294 = sext i32 2147483647 to i64
  %t295 = icmp sgt i64 %t291, %t294
  %t296 = and i1 %t295, %t292  ; upper-bound check (non-null result)
  br i1 %t296, label %L1696, label %L1697, !prof !0
L1696:
  br label %L1652  ; catenation result upper bound exceeds index subtype
L1697:
  %a.block.bytes.297 = add i64 %t284, 8  ; bounds and elements together
  %a.bounds.298 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.297)
  %a.data.299 = getelementptr i8, ptr %a.bounds.298, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.299, ptr %a.data.265, i64 %t277, i1 false)
  %t300 = getelementptr i8, ptr %a.data.299, i64 %t277
  call void @llvm.memcpy.p0.p0.i64(ptr %t300, ptr %a.data.271, i64 %t283, i1 false)
  %t301 = trunc i64 %t291 to i32
  %a1.first.addr.302 = getelementptr inbounds i32, ptr %a.bounds.298, i32 0
  store i32 %t286, ptr %a1.first.addr.302
  %a1.last.addr.303 = getelementptr inbounds i32, ptr %a.bounds.298, i32 1
  store i32 %t301, ptr %a1.last.addr.303
  %fat.data.304 = insertvalue {ptr, ptr} undef, ptr %a.data.299, 0
  %fat.305 = insertvalue {ptr, ptr} %fat.data.304, ptr %a.bounds.298, 1
  br label %L1698
L1698:
  br label %L1690
L1690:
  %t306 = phi {ptr, ptr} [ %fat.254, %L1695 ], [ %fat.305, %L1698 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12513, {ptr, ptr} %t306)
  br label %L1681
L1689:
  br label %L1681
  ; -- END IF
L1681:
  %ss.mark.held.307 = load { ptr, i64, i64 }, ptr %ss.mark.185
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.307)  ; secondary stack master left
  br label %L1667
  ; -- END IF
L1667:
  %ss.mark.held.308 = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.308)  ; secondary stack master left
  %ss.mark.held.309 = load { ptr, i64, i64 }, ptr %ss.mark.46
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.309)  ; secondary stack master left
  %ss.mark.held.310 = load { ptr, i64, i64 }, ptr %ss.mark.44
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.310)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L1658
  ; -- END LOOP (L1660)
L1660:
  %ss.mark.held.311 = load { ptr, i64, i64 }, ptr %ss.mark.44
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.311)  ; secondary stack master left
  %ss.mark.held.312 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.312)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Connect
  ; [sparrow-valkey.adb:247:4]
; ============================================================
; PROCEDURE Close
  ; [sparrow-valkey.adb:323:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__close_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ignored_s12533 = alloca i8
  %t12 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1843, label %L1842, !prof !1  ; stack extent probe
L1842:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1843
L1843:
  %this_s12532 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:325:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Active (function)
  %t6 = getelementptr i8, ptr %this_s12532, i64 226  ; field
  %t7 = call i8 @sparrow__tls__is_active_s2251480440(ptr %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L1845, label %L1846  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1845:
  ; [sparrow-valkey.adb:326:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey.adb:327:13]
  ; VAR Ignored : i8
  ; [sparrow-valkey.adb:329:13]
  ; CALL Shut_Down
  ; apply Shut_Down (procedure)
  %t10 = getelementptr i8, ptr %this_s12532, i64 226  ; field
  %t13 = load i8, ptr %ignored_s12533
  store i8 %t13, ptr %t12  ; copy-in
  call void @sparrow__tls__shut_down_s2909406275(ptr %t10, ptr %t12)
  %t14 = load i8, ptr %t12  ; copy-out
  %t17 = sext i8 %t14 to i32
  %t18 = icmp sge i32 %t17, 0
  %t19 = icmp sle i32 %t17, 4
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L1848, label %L1847, !prof !1
L1847:
  br label %L1849
L1849:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L1848:
  store i8 %t14, ptr %ignored_s12533  ; OUT param copy-back
  ; [sparrow-valkey.adb:331:10]
  ; CALL Free
  ; apply Free (procedure)
  %t23 = getelementptr i8, ptr %this_s12532, i64 226  ; field
  call void @sparrow__tls__free_s2356184169(ptr %t23)
  br label %L1844
L1846:
  br label %L1844
  ; -- END IF
L1844:
  ; [sparrow-valkey.adb:333:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t25 = getelementptr i8, ptr %this_s12532, i64 13  ; field
  %t26 = call i8 @sparrow__tls__is_open_s3542379335(ptr %t25)
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L1851, label %L1852  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1851:
  ; [sparrow-valkey.adb:334:10]
  ; CALL Close
  ; apply Close (procedure)
  %t29 = getelementptr i8, ptr %this_s12532, i64 13  ; field
  call void @sparrow__tls__close_s4137191494(ptr %t29)
  br label %L1850
L1852:
  br label %L1850
  ; -- END IF
L1850:
  ; [sparrow-valkey.adb:336:7]
  ; IF statement
  ; -- evaluate condition
  %t31 = getelementptr i8, ptr %this_s12532, i64 4  ; field
  %t32 = load i64, ptr %t31  ; .Socket
  %t34 = icmp ne i64 %t32, -1
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L1854, label %L1855  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1854:
  ; [sparrow-valkey.adb:337:10]
  ; CALL Close
  ; apply Close (procedure)
  %t38 = getelementptr i8, ptr %this_s12532, i64 4  ; field
  %t39 = load i64, ptr %t38  ; .Socket
  call void @sparrow__io__close_s2769315645(i64 %t39)
  ; [sparrow-valkey.adb:338:10]
  ; ASSIGN .Socket :=
  %t41 = getelementptr i8, ptr %this_s12532, i64 4  ; field
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %t41  ; assignment
  br label %L1853
L1855:
  br label %L1853
  ; -- END IF
L1853:
  ; [sparrow-valkey.adb:340:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t44 = getelementptr i8, ptr %this_s12532, i64 462  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t44)
  ; [sparrow-valkey.adb:341:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t46 = getelementptr i8, ptr %this_s12532, i64 483  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t46)
  ; [sparrow-valkey.adb:342:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t48 = getelementptr i8, ptr %this_s12532, i64 513  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t48)
  ; [sparrow-valkey.adb:343:7]
  ; ASSIGN .Argument_Sum :=
  %t50 = getelementptr i8, ptr %this_s12532, i64 504  ; field
  %t51 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t51, ptr %t50  ; assignment
  ; [sparrow-valkey.adb:344:7]
  ; ASSIGN .Building :=
  %t53 = getelementptr i8, ptr %this_s12532, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t53  ; assignment
  ; [sparrow-valkey.adb:345:7]
  ; ASSIGN .Sent :=
  %t56 = getelementptr i8, ptr %this_s12532, i64 509  ; field
  %t57 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t57, ptr %t56  ; assignment
  ; [sparrow-valkey.adb:346:7]
  ; ASSIGN .Taken :=
  %t59 = getelementptr i8, ptr %this_s12532, i64 534  ; field
  %t60 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t60, ptr %t59  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-valkey.adb:349:4]
; ============================================================
; PROCEDURE End_Command
  ; [sparrow-valkey.adb:361:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__end_command_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1859, label %L1858, !prof !1  ; stack extent probe
L1858:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1859
L1859:
  %this_s12536 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:363:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12536, i64 508  ; field
  %t9 = load i8, ptr %t8  ; .Building
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L1861, label %L1862  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1861:
  ; [sparrow-valkey.adb:364:10]
  ; CALL Append
  ; apply Append (procedure)
  %t12 = getelementptr i8, ptr %this_s12536, i64 462  ; field
  ; apply Header (function)
  %t14 = getelementptr i8, ptr %this_s12536, i64 504  ; field
  %t15 = load i32, ptr %t14  ; .Argument_Sum
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L1864, label %L1863, !prof !1
L1863:
  br label %L1865
L1865:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L1864:
  %t22 = call {ptr, ptr} @sparrow__valkey_protocol__header_s4000210170(i32 %t15)
  call void @sparrow__buffers__append_s3228682939(ptr %t12, {ptr, ptr} %t22)
  ; [sparrow-valkey.adb:365:10]
  ; CALL Append
  ; apply Append (procedure)
  %t24 = getelementptr i8, ptr %this_s12536, i64 462  ; field
  ; apply Content (function)
  %t26 = getelementptr i8, ptr %this_s12536, i64 483  ; field
  %t27 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t26)
  call void @sparrow__buffers__append_s3228682939(ptr %t24, {ptr, ptr} %t27)
  ; [sparrow-valkey.adb:366:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t29 = getelementptr i8, ptr %this_s12536, i64 483  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t29)
  ; [sparrow-valkey.adb:367:10]
  ; ASSIGN .Building :=
  %t31 = getelementptr i8, ptr %this_s12536, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t31  ; assignment
  ; [sparrow-valkey.adb:368:10]
  ; ASSIGN .Argument_Sum :=
  %t34 = getelementptr i8, ptr %this_s12536, i64 504  ; field
  %t35 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t35, ptr %t34  ; assignment
  ; [sparrow-valkey.adb:369:10]
  ; ASSIGN .Sent :=
  %t37 = getelementptr i8, ptr %this_s12536, i64 509  ; field
  %t39 = getelementptr i8, ptr %this_s12536, i64 509  ; field
  %t40 = load i32, ptr %t39  ; .Sent
  %t41 = add i32 0, 1
  %t43 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t40, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L1866, label %L1867, !prof !0
L1866:
  br label %L1865  ; arithmetic overflow
L1867:
  %t48 = icmp sge i32 %t44, 0
  %t49 = icmp sle i32 %t44, 2147483647
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L1869, label %L1868, !prof !1
L1868:
  br label %L1865  ; bound check
L1869:
  store i32 %t44, ptr %t37  ; assignment
  br label %L1860
L1862:
  br label %L1860
  ; -- END IF
L1860:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Start
  ; [sparrow-valkey.adb:373:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__start_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12538 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1871, label %L1870, !prof !1  ; stack extent probe
L1870:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1871
L1871:
  %this_s12537 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12538
  ; [sparrow-valkey.adb:375:7]
  ; CALL End_Command
  ; apply End_Command (procedure)
  call void @sparrow__valkey__end_command_s3557550934(ptr %this_s12537)
  ; [sparrow-valkey.adb:376:7]
  ; ASSIGN .Building :=
  %t7 = getelementptr i8, ptr %this_s12537, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t7  ; assignment
  ; [sparrow-valkey.adb:377:7]
  ; CALL Add
  ; apply Add (procedure)
  %t10 = load {ptr, ptr}, ptr %name_s12538
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12537, {ptr, ptr} %t10)
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-valkey.adb:380:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__add_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %argument_s12540 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1873, label %L1872, !prof !1  ; stack extent probe
L1872:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1873
L1873:
  %this_s12539 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %argument_s12540
  ; [sparrow-valkey.adb:382:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12539, i64 508  ; field
  %t7 = load i8, ptr %t6  ; .Building
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L1875, label %L1876  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1875:
  ; [sparrow-valkey.adb:383:10]
  ; RAISE program_error
  %t12 = getelementptr [17 x i8], ptr @.str59, i64 0, i64 0
  store ptr %t12, ptr @__pending_detail  ; the next raise's message
  %t13 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
L1876:
  br label %L1874
  ; -- END IF
L1874:
  ; [sparrow-valkey.adb:385:7]
  ; CALL Append_Argument
  ; apply Append_Argument (procedure)
  %t15 = getelementptr i8, ptr %this_s12539, i64 483  ; field
  %t16 = load {ptr, ptr}, ptr %argument_s12540
  call void @sparrow__valkey_protocol__append_argument_s3228682939(ptr %t15, {ptr, ptr} %t16)
  ; [sparrow-valkey.adb:386:7]
  ; ASSIGN .Argument_Sum :=
  %t18 = getelementptr i8, ptr %this_s12539, i64 504  ; field
  %t20 = getelementptr i8, ptr %this_s12539, i64 504  ; field
  %t21 = load i32, ptr %t20  ; .Argument_Sum
  %t22 = add i32 0, 1
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L1877, label %L1878, !prof !0
L1877:
  br label %L1879
L1879:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L1878:
  %t30 = icmp sge i32 %t25, 0
  %t31 = icmp sle i32 %t25, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L1881, label %L1880, !prof !1
L1880:
  br label %L1879  ; bound check
L1881:
  store i32 %t25, ptr %t18  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-valkey.adb:389:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__add_s2330552799(ptr nonnull noalias dereferenceable(538) %p0, i64 %p1) {
entry:
  %argument_s12542 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1883, label %L1882, !prof !1  ; stack extent probe
L1882:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1883
L1883:
  %this_s12541 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %argument_s12542
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:391:7]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Decimal_Image (function)
  %t8 = load i64, ptr %argument_s12542
  %t9 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t8)
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12541, {ptr, ptr} %t9)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Flush
  ; [sparrow-valkey.adb:394:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__flush_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1885, label %L1884, !prof !1  ; stack extent probe
L1884:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1885
L1885:
  %this_s12543 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:396:7]
  ; CALL End_Command
  ; apply End_Command (procedure)
  call void @sparrow__valkey__end_command_s3557550934(ptr %this_s12543)
  ; [sparrow-valkey.adb:397:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = getelementptr i8, ptr %this_s12543, i64 462  ; field
  %t8 = getelementptr i8, ptr %t7, i64 20  ; field
  %t9 = load i8, ptr %t8  ; .Overflowed
  %t10 = icmp ne i8 %t9, 0
  br label %Lorelse_check1889
Lorelse_check1889:
  br i1 %t10, label %Lorelse_done1888, label %Lorelse_right1887
Lorelse_right1887:
  %t12 = getelementptr i8, ptr %this_s12543, i64 483  ; field
  %t13 = getelementptr i8, ptr %t12, i64 20  ; field
  %t14 = load i8, ptr %t13  ; .Overflowed
  %t15 = icmp ne i8 %t14, 0
  br label %Lorelse_merge1890
Lorelse_merge1890:
  br label %Lorelse_done1888
Lorelse_done1888:
  %t16 = phi i1 [ true, %Lorelse_check1889 ], [ %t15, %Lorelse_merge1890 ]
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L1891, label %L1892  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1891:
  ; [sparrow-valkey.adb:398:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t20 = getelementptr [26 x i8], ptr @.str60, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd52, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12543, {ptr, ptr} %fat)
  br label %L1886
L1892:
  br label %L1886
  ; -- END IF
L1886:
  ; [sparrow-valkey.adb:400:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = getelementptr i8, ptr %this_s12543, i64 462  ; field
  %t25 = getelementptr i8, ptr %t24, i64 16  ; field
  %t26 = load i32, ptr %t25  ; .Length
  %t27 = add i32 0, 0
  %t28 = icmp sgt i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L1894, label %L1895  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1894:
  ; [sparrow-valkey.adb:401:10]
  ; CALL Send_Output
  ; apply Send_Output (procedure)
  call void @sparrow__valkey__send_output_s3557550934(ptr %this_s12543)
  br label %L1893
L1895:
  br label %L1893
  ; -- END IF
L1893:
  ret void
}


; ============================================================
; FUNCTION Reply_At
  ; [sparrow-valkey.adb:406:4]
; ============================================================
define linkonce_odr i176 @sparrow__valkey__reply_at_s2483593144(ptr nonnull readonly nocapture dereferenceable(538) %p0, i32 %p1) {
entry:
  %position_s12546 = alloca i32
  %item_s12547 = alloca [21 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t41 = alloca i168, align 8  ; the result came back as a value
  %t43 = alloca [22 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1897, label %L1896, !prof !1  ; stack extent probe
L1896:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1897
L1897:
  %this_s12545 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %position_s12546
  ; [sparrow-valkey.adb:407:7]
  ; CONST Item : ptr
  ; apply Element_At (function)
  %t7 = getelementptr i8, ptr %this_s12545, i64 513  ; field
  %t8 = getelementptr i8, ptr %t7, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Data
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = icmp eq ptr %a.data, null
  br i1 %t16, label %L1898, label %L1899, !prof !0
L1898:
  br label %L1900
L1900:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; access check (null dereference)
  unreachable
L1899:
  %t18 = add i32 0, 1
  %t20 = getelementptr i8, ptr %this_s12545, i64 513  ; field
  %t21 = getelementptr i8, ptr %t20, i64 16  ; field
  %t22 = load i32, ptr %t21  ; .Length
  %t23 = icmp slt i32 %t18, %a1.first
  %t24 = icmp sgt i32 %t18, %a1.last
  %t25 = or i1 %t23, %t24
  %t26 = icmp slt i32 %t22, %a1.first
  %t27 = or i1 %t25, %t26
  %t28 = icmp sgt i32 %t22, %a1.last
  %t29 = or i1 %t27, %t28
  %t30 = icmp sle i32 %t18, %t22
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L1901, label %L1902, !prof !0
L1901:
  br label %L1900  ; slice bound outside array
L1902:
  %t32 = sub i32 %t18, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t32  ; &A (slice'FIRST)
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t18, ptr %a1.first.addr.35
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t22, ptr %a1.last.addr.36
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t39 = load i32, ptr %position_s12546
  %t40 = call i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %fat, i32 %t39)
  store i168 %t40, ptr %t41, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12547, ptr %t41, i64 21, i1 false)
  ; [sparrow-valkey.adb:410:7]
  ; RETURN from Reply_At
  %t44 = getelementptr i8, ptr %t43, i64 0  ; field
  ; [sparrow-valkey.adb:411:19]
  ; CASE expression
  ; -- evaluate selecting expression
  %t46 = getelementptr i8, ptr %item_s12547, i64 0  ; field
  %t47 = load i8, ptr %t46  ; .Kind
  ; -- dispatch 6 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t47, label %L1909 [ i8 0, label %L1904 i8 1, label %L1905 i8 2, label %L1906 i8 3, label %L1907 i8 5, label %L1908 ]
  ; -- CASE expression alternatives
L1904:
  br label %L1910
L1910:
  br label %L1903
L1905:
  br label %L1911
L1911:
  br label %L1903
L1906:
  br label %L1912
L1912:
  br label %L1903
L1907:
  br label %L1913
L1913:
  br label %L1903
L1908:
  br label %L1914
L1914:
  br label %L1903
L1909:
  br label %L1915
L1915:
  br label %L1903
L1903:
  %t54 = phi i8 [ 0, %L1910 ], [ 1, %L1911 ], [ 2, %L1912 ], [ 3, %L1913 ], [ 5, %L1914 ], [ 4, %L1915 ]
  store i8 %t54, ptr %t44
  %t55 = getelementptr i8, ptr %t43, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr %item_s12547, i64 21, i1 false)
  %t57 = load i176, ptr %t43, align 1  ; the result travels in registers
  ret i176 %t57
}


; ============================================================
; PROCEDURE Read_Reply
  ; [sparrow-valkey.adb:421:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__read_reply_s3166641221(ptr nonnull noalias dereferenceable(538) %p0, ptr nonnull noalias nocapture dereferenceable(22) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.48 = alloca { ptr, i64, i64 }
  %ss.mark.50 = alloca { ptr, i64, i64 }
  %ss.mark.52 = alloca { ptr, i64, i64 }
  %found_s12550 = alloca [5 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t115 = alloca i176, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1917, label %L1916, !prof !1  ; stack extent probe
L1916:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1917
L1917:
  %this_s12548 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12549 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:423:7]
  ; CALL Flush
  ; apply Flush (procedure)
  call void @sparrow__valkey__flush_s3557550934(ptr %this_s12548)
  ; [sparrow-valkey.adb:425:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t10 = load i32, ptr %t9  ; .Taken
  %t12 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t13 = getelementptr i8, ptr %t12, i64 16  ; field
  %t14 = load i32, ptr %t13  ; .Length
  %t15 = icmp eq i32 %t10, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L1919, label %L1920  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1919:
  ; [sparrow-valkey.adb:426:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t19 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t19)
  ; [sparrow-valkey.adb:427:10]
  ; ASSIGN .Taken :=
  %t21 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t22 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t22, ptr %t21  ; assignment
  br label %L1918

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:428:7]
L1920:
  %t24 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t25 = load i32, ptr %t24  ; .Taken
  %t26 = add i32 0, 65536
  %t27 = icmp sge i32 %t25, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L1921, label %L1922  ; ELSIF cond
L1921:
  ; [sparrow-valkey.adb:429:10]
  ; CALL Consume
  ; apply Consume (procedure)
  %t31 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t33 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t34 = load i32, ptr %t33  ; .Taken
  call void @sparrow__buffers__consume_s2906297748(ptr %t31, i32 %t34)
  ; [sparrow-valkey.adb:430:10]
  ; ASSIGN .Taken :=
  %t36 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t37, ptr %t36  ; assignment
  br label %L1918
L1922:
  br label %L1918
  ; -- END IF
L1918:
  ; [sparrow-valkey.adb:432:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t39 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t43 = icmp sge i32 16384, 0
  %t44 = icmp sle i32 16384, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L1924, label %L1923, !prof !1
L1923:
  br label %L1925
L1925:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; bound check
  unreachable
L1924:
  call void @sparrow__buffers__reserve_s2906297748(ptr %t39, i32 16384)
  ; [sparrow-valkey.adb:433:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1926
  ; -- loop header (L1926)
L1926:
  %ss.mark.entry.49 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.49, ptr %ss.mark.48
  br label %L1927
  ; -- loop body (L1927)
L1927:
  %ss.mark.entry.51 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.51, ptr %ss.mark.50
  ; [sparrow-valkey.adb:434:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.53 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.53, ptr %ss.mark.52
  ; [sparrow-valkey.adb:435:13]
  ; CONST Found : ptr
  ; apply Scan (function)
  %t56 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t57 = getelementptr i8, ptr %t56, i64 0  ; field
  %t58 = load {ptr, ptr}, ptr %t57  ; .Data
  %a.data = extractvalue {ptr, ptr} %t58, 0
  %a.bounds = extractvalue {ptr, ptr} %t58, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t65 = icmp eq ptr %a.data, null
  br i1 %t65, label %L1929, label %L1930, !prof !0
L1929:
  br label %L1925  ; access check (null dereference)
L1930:
  %t67 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t68 = load i32, ptr %t67  ; .Taken
  %t69 = add i32 0, 1
  %t71 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t68, i32 %t69)
  %t72 = extractvalue {i32, i1} %t71, 0
  %t73 = extractvalue {i32, i1} %t71, 1
  br i1 %t73, label %L1931, label %L1932, !prof !0
L1931:
  br label %L1925  ; arithmetic overflow
L1932:
  %t75 = getelementptr i8, ptr %this_s12548, i64 513  ; field
  %t76 = getelementptr i8, ptr %t75, i64 16  ; field
  %t77 = load i32, ptr %t76  ; .Length
  %t78 = icmp slt i32 %t72, %a1.first
  %t79 = icmp sgt i32 %t72, %a1.last
  %t80 = or i1 %t78, %t79
  %t81 = icmp slt i32 %t77, %a1.first
  %t82 = or i1 %t80, %t81
  %t83 = icmp sgt i32 %t77, %a1.last
  %t84 = or i1 %t82, %t83
  %t85 = icmp sle i32 %t72, %t77
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L1933, label %L1934, !prof !0
L1933:
  br label %L1925  ; slice bound outside array
L1934:
  %t87 = sub i32 %t72, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t87  ; &A (slice'FIRST)
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t72, ptr %a1.first.addr.90
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t77, ptr %a1.last.addr.91
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t94 = call ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr} %fat)
  call void @llvm.memmove.p0.p0.i64(ptr %found_s12550, ptr %t94, i64 5, i1 false)
  ; [sparrow-valkey.adb:438:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t97 = getelementptr i8, ptr %found_s12550, i64 0  ; field
  %t98 = load i8, ptr %t97  ; .Outcome
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t98, label %L1935 [ i8 0, label %L1936 i8 2, label %L1937 i8 1, label %L1938 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L1936)
L1936:
  ; [sparrow-valkey.adb:440:19]
  ; ASSIGN Answer :=
  ; apply Reply_At (function)
  %t102 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t103 = load i32, ptr %t102  ; .Taken
  %t104 = add i32 0, 1
  %t106 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t103, i32 %t104)
  %t107 = extractvalue {i32, i1} %t106, 0
  %t108 = extractvalue {i32, i1} %t106, 1
  br i1 %t108, label %L1939, label %L1940, !prof !0
L1939:
  br label %L1925  ; arithmetic overflow
L1940:
  %t111 = icmp sge i32 %t107, 1
  %t112 = icmp sle i32 %t107, 2147483647
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L1942, label %L1941, !prof !1
L1941:
  br label %L1925  ; bound check
L1942:
  %t114 = call i176 @sparrow__valkey__reply_at_s2483593144(ptr %this_s12548, i32 %t107)
  store i176 %t114, ptr %t115, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %answer_s12549, ptr %t115, i64 22, i1 false)
  ; [sparrow-valkey.adb:441:19]
  ; ASSIGN .Taken :=
  %t118 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t120 = getelementptr i8, ptr %this_s12548, i64 534  ; field
  %t121 = load i32, ptr %t120  ; .Taken
  %t123 = getelementptr i8, ptr %found_s12550, i64 0  ; field
  %t124 = load i8, ptr %t123  ; .Outcome
  %t126 = icmp eq i8 %t124, 0
  br i1 %t126, label %L1944, label %L1943, !prof !1
L1943:
  br label %L1925  ; discriminant check failed
L1944:
  %t127 = getelementptr i8, ptr %found_s12550, i64 1  ; field
  %t128 = load i32, ptr %t127  ; .Length
  %t130 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t121, i32 %t128)
  %t131 = extractvalue {i32, i1} %t130, 0
  %t132 = extractvalue {i32, i1} %t130, 1
  br i1 %t132, label %L1945, label %L1946, !prof !0
L1945:
  br label %L1925  ; arithmetic overflow
L1946:
  %t135 = icmp sge i32 %t131, 0
  %t136 = icmp sle i32 %t131, 2147483647
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L1948, label %L1947, !prof !1
L1947:
  br label %L1925  ; bound check
L1948:
  store i32 %t131, ptr %t118  ; assignment
  ; [sparrow-valkey.adb:442:19]
  ; ASSIGN .Sent :=
  %t139 = getelementptr i8, ptr %this_s12548, i64 509  ; field
  %t141 = getelementptr i8, ptr %this_s12548, i64 509  ; field
  %t142 = load i32, ptr %t141  ; .Sent
  %t143 = add i32 0, 1
  %t145 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t142, i32 %t143)
  %t146 = extractvalue {i32, i1} %t145, 0
  %t147 = extractvalue {i32, i1} %t145, 1
  br i1 %t147, label %L1949, label %L1950, !prof !0
L1949:
  br label %L1925  ; arithmetic overflow
L1950:
  %t150 = icmp sge i32 %t146, 0
  %t151 = icmp sle i32 %t146, 2147483647
  %t152 = and i1 %t150, %t151
  br i1 %t152, label %L1952, label %L1951, !prof !1
L1951:
  br label %L1925  ; bound check
L1952:
  store i32 %t146, ptr %t139  ; assignment
  ; [sparrow-valkey.adb:443:19]
  ; RETURN from Read_Reply
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
  ; -- alternative #2 body (L1937)
L1937:
  ; [sparrow-valkey.adb:445:19]
  ; CALL Fail
  ; apply Fail (procedure)
  %t155 = getelementptr [17 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.156 = insertvalue {ptr, ptr} undef, ptr %t155, 0
  %fat.157 = insertvalue {ptr, ptr} %fat.data.156, ptr @.bnd53, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12548, {ptr, ptr} %fat.157)
  br label %L1935
  ; -- alternative #3 body (L1938)
L1938:
  ; [sparrow-valkey.adb:447:19]
  ; CALL Receive_More
  ; apply Receive_More (procedure)
  call void @sparrow__valkey__receive_more_s3557550934(ptr %this_s12548)
  br label %L1935
  ; -- END CASE (L1935)
L1935:
  %ss.mark.held.159 = load { ptr, i64, i64 }, ptr %ss.mark.52
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.159)  ; secondary stack master left
  %ss.mark.held.160 = load { ptr, i64, i64 }, ptr %ss.mark.50
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.160)  ; secondary stack master left
  %ss.mark.held.161 = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.161)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L1926
  ; -- END LOOP (L1928)
L1928:
  %ss.mark.held.162 = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.162)  ; secondary stack master left
  %ss.mark.held.163 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.163)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Text
  ; [sparrow-valkey.adb:453:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr nonnull readonly nocapture dereferenceable(538) %p0, ptr nonnull readonly dereferenceable(22) %p1) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1954, label %L1953, !prof !1  ; stack extent probe
L1953:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1954
L1954:
  %this_s12551 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12552 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:454:22]
  ; RETURN from Text
  ; apply Slice (function)
  %t6 = getelementptr i8, ptr %this_s12551, i64 513  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t7  ; .Data
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = icmp eq ptr %a.data, null
  br i1 %t15, label %L1955, label %L1956, !prof !0
L1955:
  br label %L1957
L1957:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null dereference)
  unreachable
L1956:
  %t17 = add i32 0, 1
  %t19 = getelementptr i8, ptr %this_s12551, i64 513  ; field
  %t20 = getelementptr i8, ptr %t19, i64 16  ; field
  %t21 = load i32, ptr %t20  ; .Length
  %t22 = icmp slt i32 %t17, %a1.first
  %t23 = icmp sgt i32 %t17, %a1.last
  %t24 = or i1 %t22, %t23
  %t25 = icmp slt i32 %t21, %a1.first
  %t26 = or i1 %t24, %t25
  %t27 = icmp sgt i32 %t21, %a1.last
  %t28 = or i1 %t26, %t27
  %t29 = icmp sle i32 %t17, %t21
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L1958, label %L1959, !prof !0
L1958:
  br label %L1957  ; slice bound outside array
L1959:
  %t31 = sub i32 %t17, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t31  ; &A (slice'FIRST)
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t17, ptr %a1.first.addr.34
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t21, ptr %a1.last.addr.35
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t39 = getelementptr i8, ptr %answer_s12552, i64 1  ; field
  %t40 = getelementptr i8, ptr %t39, i64 1  ; field
  %t41 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %fat, ptr %t40)
  %a.data.42 = extractvalue {ptr, ptr} %t41, 0
  %a.bounds.43 = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = sext i32 %a1.first.45 to i64
  %t49 = sext i32 %a1.last.47 to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = mul i64 %t53, 1
  %a.block.bytes = add i64 %t54, 8  ; bounds and elements together
  %a.bounds.56 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.57 = getelementptr i8, ptr %a.bounds.56, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.56, ptr %a.bounds.43, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.57, ptr %a.data.42, i64 %t54, i1 false)
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %a.bounds.56, 1
  ret {ptr, ptr} %fat.59
}


; ============================================================
; FUNCTION Item
  ; [sparrow-valkey.adb:456:4]
; ============================================================
; PROCEDURE Run
  ; [sparrow-valkey.adb:474:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__run_s3166641221(ptr nonnull noalias dereferenceable(538) %p0, ptr nonnull noalias dereferenceable(22) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1983, label %L1982, !prof !1  ; stack extent probe
L1982:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1983
L1983:
  %this_s12562 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12563 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:476:7]
  ; CALL Read_Reply
  ; apply Read_Reply (procedure)
  call void @sparrow__valkey__read_reply_s3166641221(ptr %this_s12562, ptr %answer_s12563)
  ; [sparrow-valkey.adb:477:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = getelementptr i8, ptr %answer_s12563, i64 0  ; field
  %t11 = load i8, ptr %t10  ; .Kind
  %t13 = icmp eq i8 %t11, 1
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L1985, label %L1986  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1985:
  ; [sparrow-valkey.adb:478:10]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Text (function)
  %t18 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %this_s12562, ptr %answer_s12563)
  %t19 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t18)
  call void @__ada_pend_message({ptr, ptr} %t19)
  %t20 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t20)  ; raise statement
  unreachable
L1986:
  br label %L1984
  ; -- END IF
L1984:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Unexpected
  ; [sparrow-valkey.adb:482:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__valkey__unexpected_s2337787183(ptr nonnull readonly dereferenceable(538) %p0, ptr nonnull readonly nocapture dereferenceable(22) %p1) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1988, label %L1987, !prof !1  ; stack extent probe
L1987:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1988
L1988:
  %this_s12565 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12566 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:483:101]
  ; RETURN from Unexpected
  %t5 = getelementptr [7 x i8], ptr @.str62, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd54, 1
  ; apply To_Str (function)
  %t9 = getelementptr i8, ptr %this_s12565, i64 438  ; field
  %t10 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t9)
  %t11 = getelementptr [16 x i8], ptr @.str63, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd55, 1
  ; apply To_Str (function)
  %t16 = getelementptr i8, ptr %answer_s12566, i64 0  ; field
  %t17 = load i8, ptr %t16  ; .Kind
  %t18 = sext i8 %t17 to i32
  %t19 = call {ptr, ptr} @__ada_enum_image(ptr @.enum_lit1, i32 6, i32 %t18)  ; 'IMAGE
  %t20 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t19)
  %t21 = getelementptr [6 x i8], ptr @.str64, i64 0, i64 0
  %fat.data.22 = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat.23 = insertvalue {ptr, ptr} %fat.data.22, ptr @.bnd56, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.data.35 = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %fat.13, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %a.data.41 = extractvalue {ptr, ptr} %fat.13, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %a.data.47 = extractvalue {ptr, ptr} %t20, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %fat.23, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %a.data.53 = extractvalue {ptr, ptr} %fat.23, 0
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = sext i32 %a1.first.32 to i64
  %t61 = sext i32 %a1.last.34 to i64
  %t62 = sub i64 %t61, %t60
  %t63 = add i64 %t62, 1
  %t64 = icmp sgt i64 %t60, %t61
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = add i64 %t59, %t65
  %t67 = sext i32 %a1.first.38 to i64
  %t68 = sext i32 %a1.last.40 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t73 = add i64 %t66, %t72
  %t74 = sext i32 %a1.first.44 to i64
  %t75 = sext i32 %a1.last.46 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = add i64 %t73, %t79
  %t81 = sext i32 %a1.first.50 to i64
  %t82 = sext i32 %a1.last.52 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = add i64 %t80, %t86
  %t88 = icmp eq i64 %t59, 0
  %t89 = select i1 %t88, i32 %a1.first.32, i32 %a1.first  ; result low (null-left → right's low)
  %t90 = icmp eq i64 %t66, 0
  %t91 = select i1 %t90, i32 %a1.first.38, i32 %t89  ; result low (null-left → right's low)
  %t92 = icmp eq i64 %t73, 0
  %t93 = select i1 %t92, i32 %a1.first.44, i32 %t91  ; result low (null-left → right's low)
  %t94 = icmp eq i64 %t80, 0
  %t95 = select i1 %t94, i32 %a1.first.50, i32 %t93  ; result low (null-left → right's low)
  %t96 = sext i32 %t95 to i64
  %t97 = add i64 %t96, %t87
  %t98 = sub i64 %t97, 1  ; low + total_len - 1
  %t99 = sext i32 %a1.last.52 to i64
  %t100 = select i1 %t94, i64 %t99, i64 %t98  ; result high (null-left → right's high)
  %t101 = icmp ne i64 %t87, 0
  %t103 = sext i32 2147483647 to i64
  %t104 = icmp sgt i64 %t100, %t103
  %t105 = and i1 %t104, %t101  ; upper-bound check (non-null result)
  br i1 %t105, label %L1989, label %L1990, !prof !0
L1989:
  br label %L1991
L1991:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t106)  ; catenation result upper bound exceeds index subtype
  unreachable
L1990:
  %a.block.bytes = add i64 %t87, 8  ; bounds and elements together
  %a.bounds.108 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.109 = getelementptr i8, ptr %a.bounds.108, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.109, ptr %a.data, i64 %t59, i1 false)
  %t110 = getelementptr i8, ptr %a.data.109, i64 %t59
  call void @llvm.memcpy.p0.p0.i64(ptr %t110, ptr %a.data.35, i64 %t65, i1 false)
  %t111 = add i64 %t59, %t65  ; past operand 2
  %t112 = getelementptr i8, ptr %a.data.109, i64 %t111
  call void @llvm.memcpy.p0.p0.i64(ptr %t112, ptr %a.data.41, i64 %t72, i1 false)
  %t113 = add i64 %t111, %t72  ; past operand 3
  %t114 = getelementptr i8, ptr %a.data.109, i64 %t113
  call void @llvm.memcpy.p0.p0.i64(ptr %t114, ptr %a.data.47, i64 %t79, i1 false)
  %t115 = add i64 %t113, %t79  ; past operand 4
  %t116 = getelementptr i8, ptr %a.data.109, i64 %t115
  call void @llvm.memcpy.p0.p0.i64(ptr %t116, ptr %a.data.53, i64 %t86, i1 false)
  %t117 = trunc i64 %t100 to i32
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  store i32 %t95, ptr %a1.first.addr.118
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  store i32 %t117, ptr %a1.last.addr.119
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %a.data.109, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr %a.bounds.108, 1
  ret {ptr, ptr} %fat.121
}


; ============================================================
; FUNCTION Get
  ; [sparrow-valkey.adb:485:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__valkey__get_s3724478544(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %key_s12568 = alloca {ptr, ptr}
  %default_s12569 = alloca {ptr, ptr}
  %answer_s12570 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1993, label %L1992, !prof !1  ; stack extent probe
L1992:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1993
L1993:
  %this_s12567 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12568
  store {ptr, ptr} %p2, ptr %default_s12569
  ; [sparrow-valkey.adb:486:7]
  ; VAR Answer : ptr
  %t5 = getelementptr i8, ptr %answer_s12570, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 22, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %answer_s12570, i64 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Kind default
  store i8 4, ptr %t8
  %t9 = getelementptr i8, ptr %t6, i64 1  ; Item
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Kind default
  store i8 6, ptr %t11
  %t12 = add i32 0, 0
  %t13 = getelementptr i8, ptr %t9, i64 9  ; Number default
  %t14 = sext i32 %t12 to i64
  store i64 %t14, ptr %t13
  %t15 = add i32 0, 1
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L1995, label %L1994, !prof !1
L1994:
  br label %L1996
L1996:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L1995:
  %t22 = getelementptr i8, ptr %t9, i64 17  ; Next default
  store i32 %t15, ptr %t22
  %t23 = getelementptr i8, ptr %t9, i64 1  ; Text
  %t24 = add i32 0, 1
  %t27 = icmp sge i32 %t24, 1
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L1998, label %L1997, !prof !1
L1997:
  br label %L1996  ; bound check
L1998:
  %t30 = getelementptr i8, ptr %t23, i64 0  ; First default
  store i32 %t24, ptr %t30
  %t31 = add i32 0, 0
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L2000, label %L1999, !prof !1
L1999:
  br label %L1996  ; bound check
L2000:
  %t37 = getelementptr i8, ptr %t23, i64 4  ; Last default
  store i32 %t31, ptr %t37
  ; [sparrow-valkey.adb:488:7]
  ; CALL Start
  ; apply Start (procedure)
  %t39 = getelementptr [3 x i8], ptr @.str65, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd57, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12567, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:489:7]
  ; CALL Add
  ; apply Add (procedure)
  %t43 = load {ptr, ptr}, ptr %key_s12568
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12567, {ptr, ptr} %t43)
  ; [sparrow-valkey.adb:490:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12567, ptr %answer_s12570)
  ; [sparrow-valkey.adb:491:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t47 = getelementptr i8, ptr %answer_s12570, i64 0  ; field
  %t48 = load i8, ptr %t47  ; .Kind
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t48, label %L2004 [ i8 3, label %L2002 i8 4, label %L2003 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L2002)
L2002:
  ; [sparrow-valkey.adb:492:25]
  ; RETURN from Get
  ; apply Text (function)
  %t51 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %this_s12567, ptr %answer_s12570)
  %a.data = extractvalue {ptr, ptr} %t51, 0
  %a.bounds = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t58 = sext i32 %a1.first to i64
  %t59 = sext i32 %a1.last to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = mul i64 %t63, 1
  %a.block.bytes = add i64 %t64, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.66, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t64, i1 false)
  %fat.data.68 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.69 = insertvalue {ptr, ptr} %fat.data.68, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.69
  ; -- alternative #2 body (L2003)
L2003:
  ; [sparrow-valkey.adb:493:25]
  ; RETURN from Get
  %t70 = load {ptr, ptr}, ptr %default_s12569
  %a.data.71 = extractvalue {ptr, ptr} %t70, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %t77 = sext i32 %a1.first.74 to i64
  %t78 = sext i32 %a1.last.76 to i64
  %t79 = sub i64 %t78, %t77
  %t80 = add i64 %t79, 1
  %t81 = icmp sgt i64 %t77, %t78
  %t82 = select i1 %t81, i64 0, i64 %t80
  %t83 = mul i64 %t82, 1
  %a.block.bytes.84 = add i64 %t83, 8  ; bounds and elements together
  %a.bounds.85 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.84)
  %a.data.86 = getelementptr i8, ptr %a.bounds.85, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.85, ptr %a.bounds.72, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.86, ptr %a.data.71, i64 %t83, i1 false)
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %a.data.86, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %a.bounds.85, 1
  ret {ptr, ptr} %fat.88
  ; -- alternative #3 body (L2004)
L2004:
  ; [sparrow-valkey.adb:494:25]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Unexpected (function)
  %t91 = call {ptr, ptr} @sparrow__valkey__unexpected_s2337787183(ptr %this_s12567, ptr %answer_s12570)
  %t92 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t91)
  call void @__ada_pend_message({ptr, ptr} %t92)
  %t93 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t93)  ; raise statement
  unreachable
  ; -- END CASE (L2001)
L2001:
  br label %L2005
L2005:
  %t94 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t94)  ; missing return
  unreachable
}


; ============================================================
; PROCEDURE Set
  ; [sparrow-valkey.adb:498:4]
; ============================================================
; PROCEDURE Delete
  ; [sparrow-valkey.adb:511:4]
; ============================================================
define linkonce_odr void @sparrow__valkey__delete_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %key_s12577 = alloca {ptr, ptr}
  %answer_s12578 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2019, label %L2018, !prof !1  ; stack extent probe
L2018:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2019
L2019:
  %this_s12576 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12577
  ; [sparrow-valkey.adb:512:7]
  ; VAR Answer : ptr
  %t5 = getelementptr i8, ptr %answer_s12578, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 22, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %answer_s12578, i64 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Kind default
  store i8 4, ptr %t8
  %t9 = getelementptr i8, ptr %t6, i64 1  ; Item
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Kind default
  store i8 6, ptr %t11
  %t12 = add i32 0, 0
  %t13 = getelementptr i8, ptr %t9, i64 9  ; Number default
  %t14 = sext i32 %t12 to i64
  store i64 %t14, ptr %t13
  %t15 = add i32 0, 1
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L2021, label %L2020, !prof !1
L2020:
  br label %L2022
L2022:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L2021:
  %t22 = getelementptr i8, ptr %t9, i64 17  ; Next default
  store i32 %t15, ptr %t22
  %t23 = getelementptr i8, ptr %t9, i64 1  ; Text
  %t24 = add i32 0, 1
  %t27 = icmp sge i32 %t24, 1
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L2024, label %L2023, !prof !1
L2023:
  br label %L2022  ; bound check
L2024:
  %t30 = getelementptr i8, ptr %t23, i64 0  ; First default
  store i32 %t24, ptr %t30
  %t31 = add i32 0, 0
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L2026, label %L2025, !prof !1
L2025:
  br label %L2022  ; bound check
L2026:
  %t37 = getelementptr i8, ptr %t23, i64 4  ; Last default
  store i32 %t31, ptr %t37
  ; [sparrow-valkey.adb:514:7]
  ; CALL Start
  ; apply Start (procedure)
  %t39 = getelementptr [3 x i8], ptr @.str68, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd60, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12576, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:515:7]
  ; CALL Add
  ; apply Add (procedure)
  %t43 = load {ptr, ptr}, ptr %key_s12577
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12576, {ptr, ptr} %t43)
  ; [sparrow-valkey.adb:516:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12576, ptr %answer_s12578)
  ret void
}


; ============================================================
; FUNCTION Number_Of
  ; [sparrow-valkey.adb:520:4]
; ============================================================
; FUNCTION Exists
  ; [sparrow-valkey.adb:530:4]
; ============================================================
; FUNCTION Increment
  ; [sparrow-valkey.adb:537:4]
; ============================================================
; FUNCTION Increment
  ; [sparrow-valkey.adb:545:4]
; ============================================================
; FUNCTION Set_If_Absent
  ; [sparrow-valkey.adb:573:4]
; ============================================================
; FUNCTION Expire
  ; [sparrow-valkey.adb:587:4]
; Package body elaboration
define linkonce_odr void @sparrow__valkey___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__valkey__is_connected_s3243197883.elab  ; Is_Connected body elaborated
  store i1 true, ptr @sparrow__valkey__replies_due_s4181397617.elab  ; Replies_Due body elaborated
  store i1 true, ptr @sparrow__valkey__kind_s3476721760.elab  ; Kind body elaborated
  store i1 true, ptr @sparrow__valkey__number_s3390785695.elab  ; Number body elaborated
  store i1 true, ptr @sparrow__valkey__count_s2509566663.elab  ; Count body elaborated
  store i1 true, ptr @sparrow__valkey__server_at_s2588335536.elab  ; Server_At body elaborated
  store i1 true, ptr @sparrow__valkey__connect_s2833065568.elab  ; Connect body elaborated
  store i1 true, ptr @sparrow__valkey__close_s3557550934.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__valkey__finalize_s3557550934.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__valkey__start_s3122384204.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__valkey__add_s3122384204.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__valkey__add_s2330552799.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__valkey__flush_s3557550934.elab  ; Flush body elaborated
  store i1 true, ptr @sparrow__valkey__read_reply_s3166641221.elab  ; Read_Reply body elaborated
  store i1 true, ptr @sparrow__valkey__text_s2337787183.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__valkey__item_s4082070171.elab  ; Item body elaborated
  store i1 true, ptr @sparrow__valkey__get_s3724478544.elab  ; Get body elaborated
  store i1 true, ptr @sparrow__valkey__set_s2930800625.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__valkey__delete_s3122384204.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__valkey__exists_s2865519297.elab  ; Exists body elaborated
  store i1 true, ptr @sparrow__valkey__increment_s4088431460.elab  ; Increment body elaborated
  store i1 true, ptr @sparrow__valkey__increment_s3767309237.elab  ; Increment body elaborated
  store i1 true, ptr @sparrow__valkey__set_if_absent_s3835330728.elab  ; Set_If_Absent body elaborated
  store i1 true, ptr @sparrow__valkey__expire_s3825336290.elab  ; Expire body elaborated
  store i1 true, ptr @sparrow__valkey.elab  ; Valkey body elaborated
  ret void
}


; String constants
@sparrow__valkey.elab = linkonce_odr global i1 false
@sparrow__valkey__server_at_s2588335536.elab = linkonce_odr global i1 false
@sparrow__valkey__is_connected_s3243197883.elab = linkonce_odr global i1 false
@sparrow__valkey__connect_s2833065568.elab = linkonce_odr global i1 false
@sparrow__valkey__close_s3557550934.elab = linkonce_odr global i1 false
@sparrow__valkey__replies_due_s4181397617.elab = linkonce_odr global i1 false
@sparrow__valkey__get_s3724478544.elab = linkonce_odr global i1 false
@sparrow__valkey__set_s2930800625.elab = linkonce_odr global i1 false
@sparrow__valkey__delete_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__exists_s2865519297.elab = linkonce_odr global i1 false
@sparrow__valkey__increment_s4088431460.elab = linkonce_odr global i1 false
@sparrow__valkey__increment_s3767309237.elab = linkonce_odr global i1 false
@sparrow__valkey__set_if_absent_s3835330728.elab = linkonce_odr global i1 false
@sparrow__valkey__expire_s3825336290.elab = linkonce_odr global i1 false
@sparrow__valkey__start_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__add_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__add_s2330552799.elab = linkonce_odr global i1 false
@sparrow__valkey__flush_s3557550934.elab = linkonce_odr global i1 false
@sparrow__valkey__read_reply_s3166641221.elab = linkonce_odr global i1 false
@sparrow__valkey__kind_s3476721760.elab = linkonce_odr global i1 false
@sparrow__valkey__text_s2337787183.elab = linkonce_odr global i1 false
@sparrow__valkey__number_s3390785695.elab = linkonce_odr global i1 false
@sparrow__valkey__count_s2509566663.elab = linkonce_odr global i1 false
@sparrow__valkey__item_s4082070171.elab = linkonce_odr global i1 false
@sparrow__valkey__finalize_s3557550934.elab = linkonce_odr global i1 false
@starts_s12473.elab = linkonce_odr global i1 false
@decoded_s12475.elab = linkonce_odr global i1 false
@whole_s12480.elab = linkonce_odr global i1 false
@.str19 = private unnamed_addr constant [9 x i8] c"valkey://", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [8 x i8] c"redis://", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [9 x i8] c"valkey://", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [10 x i8] c"valkeys://", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [9 x i8] c"rediss://", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [10 x i8] c"valkeys://", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [49 x i8] c"a server URL starts with valkey:// or valkeys://\00", align 2
@.str26 = private unnamed_addr constant [29 x i8] c"a bad host in the server URL\00", align 2
@.str27 = private unnamed_addr constant [29 x i8] c"a bad host in the server URL\00", align 2
@.str28 = private unnamed_addr constant [37 x i8] c"a bad host or port in the server URL\00", align 2
@.str29 = private unnamed_addr constant [31 x i8] c"a bad number in the server URL\00", align 2
@.str30 = private unnamed_addr constant [31 x i8] c"a bad number in the server URL\00", align 2
@.str31 = private unnamed_addr constant [40 x i8] c"a number out of range in the server URL\00", align 2
@.str32 = private unnamed_addr constant [36 x i8] c"a broken %-escape in the server URL\00", align 2
@.str33 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [17 x i8] c"timed out sending", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [17 x i8] c"timed out sending", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [25 x i8] c"a reply too large to hold", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [29 x i8] c"timed out waiting for a reply", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [32 x i8] c"the server closed the connection", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [32 x i8] c"the server closed the connection", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [29 x i8] c"timed out waiting for a reply", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [17 x i8] c"Add before Start\00", align 2
@.str60 = private unnamed_addr constant [26 x i8] c"commands too large to send", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [17 x i8] c"a malformed reply", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [16 x i8] c": an unexpected ", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.enum_lit1_0 = private unnamed_addr constant [7 x i8] c"STATUS\00"
@.enum_lit1_1 = private unnamed_addr constant [6 x i8] c"ERROR\00"
@.enum_lit1_2 = private unnamed_addr constant [7 x i8] c"NUMBER\00"
@.enum_lit1_3 = private unnamed_addr constant [5 x i8] c"TEXT\00"
@.enum_lit1_4 = private unnamed_addr constant [4 x i8] c"NIL\00"
@.enum_lit1_5 = private unnamed_addr constant [5 x i8] c"LIST\00"
@.enum_lit1 = private unnamed_addr constant [6 x {ptr, i32}] [{ptr, i32} {ptr @.enum_lit1_0, i32 6}, {ptr, i32} {ptr @.enum_lit1_1, i32 5}, {ptr, i32} {ptr @.enum_lit1_2, i32 6}, {ptr, i32} {ptr @.enum_lit1_3, i32 4}, {ptr, i32} {ptr @.enum_lit1_4, i32 3}, {ptr, i32} {ptr @.enum_lit1_5, i32 4}]
@.str64 = private unnamed_addr constant [6 x i8] c" reply", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str65 = private unnamed_addr constant [3 x i8] c"GET", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str68 = private unnamed_addr constant [3 x i8] c"DEL", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
define linkonce_odr void @sparrow__valkey__server.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 81  ; Trust_File
  call void @sparrow__strings__str_unbound.finalize(ptr %t2)
  %t3 = getelementptr i8, ptr %t1, i64 52  ; Password
  call void @sparrow__strings__str_unbound.finalize(ptr %t3)
  %t4 = getelementptr i8, ptr %t1, i64 28  ; User
  call void @sparrow__strings__str_unbound.finalize(ptr %t4)
  %t5 = getelementptr i8, ptr %t1, i64 0  ; Host
  call void @sparrow__strings__str_unbound.finalize(ptr %t5)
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
  br label %L2113
L2115:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2114
L2113:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L2117 unwind label %L2116
L2117:
  br label %L2118
L2116:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2115
L2114:
  store i8 1, ptr @__finalize_failed
  br label %L2118
L2118:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

define linkonce_odr void @sparrow__valkey__sessions__valkey_table.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 8  ; Prefix
  call void @sparrow__strings__str_unbound.finalize(ptr %t2)
  ret void
}

declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__tls__send_s4091191834(ptr nonnull dereferenceable(212), {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr nonnull readonly dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__send_s3252951851(i64, {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__io__message_s3648455260(ptr nonnull readonly dereferenceable(5))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__buffers__capacity_s2381659130(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__tls__receive_s4091191834(ptr nonnull dereferenceable(212), ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__receive_s3252951851(i64, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__connect_s2480532474(ptr nonnull readonly dereferenceable(17), i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(5), i64)  ; SEPARATE-boundary callee
declare void @sparrow__tls__open_client_s2706797692(ptr nonnull dereferenceable(213), i8, {ptr, ptr}, i8)  ; SEPARATE-boundary callee
declare i8 @sparrow__tls__is_open_s3542379335(ptr nonnull readonly dereferenceable(213))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr nonnull readonly dereferenceable(213))  ; SEPARATE-boundary callee
declare void @sparrow__tls__start_client_s3993820098(ptr nonnull dereferenceable(212), ptr nonnull readonly dereferenceable(213), i64, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__tls__handshake_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare i8 @sparrow__tls__is_active_s2251480440(ptr nonnull readonly dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__tls__shut_down_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare void @sparrow__tls__free_s2356184169(ptr nonnull dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__tls__close_s4137191494(ptr nonnull dereferenceable(213))  ; SEPARATE-boundary callee
declare void @sparrow__io__close_s2769315645(i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
define linkonce_odr {ptr, ptr} @sparrow__valkey__sessions__read_s3009750785.link(ptr %__parent_frame, i64 %p0, {ptr, ptr} %p1) {
  %__r = tail call {ptr, ptr} @sparrow__valkey__sessions__read_s3009750785(i64 %p0, {ptr, ptr} %p1)
  ret {ptr, ptr} %__r
}
define linkonce_odr void @sparrow__valkey__sessions__write_s3295467566.link(ptr %__parent_frame, i64 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i64 %p4) {
  tail call void @sparrow__valkey__sessions__write_s3295467566(i64 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i64 %p4)
  ret void
}
define linkonce_odr void @sparrow__valkey__sessions__delete_s2813789939.link(ptr %__parent_frame, i64 %p0, {ptr, ptr} %p1) {
  tail call void @sparrow__valkey__sessions__delete_s2813789939(i64 %p0, {ptr, ptr} %p1)
  ret void
}
define linkonce_odr void @sparrow__valkey__sessions__delete_user_s2813789939.link(ptr %__parent_frame, i64 %p0, {ptr, ptr} %p1) {
  tail call void @sparrow__valkey__sessions__delete_user_s2813789939(i64 %p0, {ptr, ptr} %p1)
  ret void
}
!7 = !{i8 0, i8 3}
