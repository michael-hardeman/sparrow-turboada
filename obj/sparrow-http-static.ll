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
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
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
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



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
declare i8 @sparrow__http__compression__accepts_gzip_s3862502820({ptr, ptr})
declare i8 @sparrow__http__compression__compressible_s3862502820({ptr, ptr})
declare void @sparrow__http__compression__apply_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare i136 @sparrow__http__ranges__parse_s2438834151({ptr, ptr}, i64)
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

  ; [sparrow-http-static.ads:45:4]
  ; CONST Max_File_Size : i32

; ============================================================
; FUNCTION Media_Type_Of
  ; [sparrow-http-static.adb:14:4]
; ============================================================
define {ptr, ptr} @sparrow__http__static__media_type_of_s2511072277({ptr, ptr} %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %file_name_s12496 = alloca {ptr, ptr}
  %dot_s12497 = alloca i32
  %index_s12498 = alloca i32  ; loop parameter
  %extension_s12499 = getelementptr i8, ptr %__frame_base, i64 0  ; Extension in the activation record
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.144 = alloca [2 x i32]  ; bounds for 1 dims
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
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %file_name_s12496
  ; [sparrow-http-static.adb:15:7]
  ; VAR Dot : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %dot_s12497
  ; [sparrow-http-static.adb:17:7]
  ; FOR Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t6 = load {ptr, ptr}, ptr %file_name_s12496
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Index.range.null, label %L6, label %L3, !prof !5  ; -> loop.exit / loop.init
L3:
  store i32 %a1.last, ptr %index_s12498
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L4
L4:
  %t14 = load i32, ptr %index_s12498
  ; [sparrow-http-static.adb:18:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  ; apply File_Name (symbol)
  %t15 = load {ptr, ptr}, ptr %file_name_s12496
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %t22 = load i32, ptr %index_s12498
  %t23 = sext i32 %t22 to i64
  %t24 = sext i32 %a1.first.19 to i64
  %elt.offset = sub nsw i64 %t23, %t24  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t28 = add i8 0, 47
  %t29 = icmp eq i8 %a.elt, %t28
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L6, label %L7
L7:
  ; [sparrow-http-static.adb:19:10]
  ; IF statement
  ; -- evaluate condition
  ; apply File_Name (symbol)
  %t32 = load {ptr, ptr}, ptr %file_name_s12496
  %a.data.33 = extractvalue {ptr, ptr} %t32, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = load i32, ptr %index_s12498
  %t40 = sext i32 %t39 to i64
  %t41 = sext i32 %a1.first.36 to i64
  %elt.offset.42 = sub nsw i64 %t40, %t41  ; index - A'FIRST
  %a.elt.addr.43 = getelementptr inbounds i8, ptr %a.data.33, i64 %elt.offset.42  ; &A (I)
  %a.elt.44 = load i8, ptr %a.elt.addr.43  ; A (I)
  %t45 = add i8 0, 46
  %t46 = icmp eq i8 %a.elt.44, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L9, label %L10  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L9:
  ; [sparrow-http-static.adb:20:13]
  ; ASSIGN Dot :=
  %t49 = load i32, ptr %index_s12498
  store i32 %t49, ptr %dot_s12497  ; assignment
  ; [sparrow-http-static.adb:21:13]
  ; EXIT (innermost loop)
  br label %L6  ; unconditional exit
L10:
  br label %L8
  ; -- END IF
L8:
  br label %L5
L5:
  %Index.at.last = icmp eq i32 %t14, %a1.first
  br i1 %Index.at.last, label %L6, label %L11  ; -> loop.exit / loop.inc
L11:
  %t52 = sub nsw i32 %t14, 1
  store i32 %t52, ptr %index_s12498
  br label %L4
L6:
  ; [sparrow-http-static.adb:24:7]
  ; IF statement
  ; -- evaluate condition
  %t53 = load i32, ptr %dot_s12497
  %t54 = add i32 0, 0
  %t55 = icmp eq i32 %t53, %t54
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br label %Lorelse_check15
Lorelse_check15:
  br i1 %t57, label %Lorelse_done14, label %Lorelse_right13
Lorelse_right13:
  %t58 = load i32, ptr %dot_s12497
  %t60 = load {ptr, ptr}, ptr %file_name_s12496
  %a.bounds.61 = extractvalue {ptr, ptr} %t60, 1
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = icmp eq i32 %t58, %a1.last.63
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br label %Lorelse_merge16
Lorelse_merge16:
  br label %Lorelse_done14
Lorelse_done14:
  %t67 = phi i1 [ true, %Lorelse_check15 ], [ %t66, %Lorelse_merge16 ]
  %t68 = zext i1 %t67 to i8
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L17, label %L18  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L17:
  ; [sparrow-http-static.adb:25:10]
  ; RETURN from Media_Type_Of
  %t70 = getelementptr [24 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t70, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.data.73 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.74 = extractvalue {ptr, ptr} %fat, 1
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
  %t85 = mul i64 %t84, 1
  %a.block.bytes = add i64 %t85, 8  ; bounds and elements together
  %a.bounds.87 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.88 = getelementptr i8, ptr %a.bounds.87, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.87, ptr %a.bounds.74, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.88, ptr %a.data.73, i64 %t85, i1 false)
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %a.data.88, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr %a.bounds.87, 1
  ret {ptr, ptr} %fat.90
L18:
  br label %L12
  ; -- END IF
L12:
  ; [sparrow-http-static.adb:28:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-static.adb:29:10]
  ; CONST Extension : {ptr, ptr}
  ; apply File_Name (symbol)
  %t91 = load {ptr, ptr}, ptr %file_name_s12496
  %a.data.92 = extractvalue {ptr, ptr} %t91, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t98 = load i32, ptr %dot_s12497
  %t99 = add i32 0, 1
  %t101 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t98, i32 %t99)
  %t102 = extractvalue {i32, i1} %t101, 0
  %t103 = extractvalue {i32, i1} %t101, 1
  br i1 %t103, label %L19, label %L20, !prof !0
L19:
  br label %L21
L21:
  %t104 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t104)  ; arithmetic overflow
  unreachable
L20:
  %t106 = load {ptr, ptr}, ptr %file_name_s12496
  %a.bounds.107 = extractvalue {ptr, ptr} %t106, 1
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t110 = icmp slt i32 %t102, %a1.first.95
  %t111 = icmp sgt i32 %t102, %a1.last.97
  %t112 = or i1 %t110, %t111
  %t113 = icmp slt i32 %a1.last.109, %a1.first.95
  %t114 = or i1 %t112, %t113
  %t115 = icmp sgt i32 %a1.last.109, %a1.last.97
  %t116 = or i1 %t114, %t115
  %t117 = icmp sle i32 %t102, %a1.last.109
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L22, label %L23, !prof !0
L22:
  br label %L21  ; slice bound outside array
L23:
  %t119 = sub i32 %t102, %a1.first.95
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.92, i32 %t119  ; &A (slice'FIRST)
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t102, ptr %a1.first.addr.122
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.109, ptr %a1.last.addr.123
  %fat.data.124 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.125 = insertvalue {ptr, ptr} %fat.data.124, ptr %a.bounds.slot, 1
  %a.data.126 = extractvalue {ptr, ptr} %fat.125, 0
  %a.bounds.127 = extractvalue {ptr, ptr} %fat.125, 1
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
  %stack.now.138 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.139 = ptrtoint ptr %stack.now.138 to i64
  %frame.reaches = sub i64 %stack.now.addr.139, %t137  ; where this frame reaches
  %stack.floor.141 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.142 = icmp ugt i64 %frame.reaches, %stack.floor.141
  br i1 %stack.fits.142, label %L25, label %L24, !prof !1  ; stack extent probe
L24:
  call void @__ada_stack_check(i64 %t137)  ; storage exhaustion check
  br label %L25
L25:
  %t143 = alloca i8, i64 %t137, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t143)
  call void @llvm.memcpy.p0.p0.i64(ptr %t143, ptr %a.data.126, i64 %t137, i1 false)
  %a1.first.addr.145 = getelementptr inbounds i32, ptr %a.bounds.slot.144, i32 0
  store i32 %a1.first.129, ptr %a1.first.addr.145
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.slot.144, i32 1
  store i32 %a1.last.131, ptr %a1.last.addr.146
  %fat.data.147 = insertvalue {ptr, ptr} undef, ptr %t143, 0
  %fat.148 = insertvalue {ptr, ptr} %fat.data.147, ptr %a.bounds.slot.144, 1
  store {ptr, ptr} %fat.148, ptr %extension_s12499
  store i1 true, ptr @ext_s12500.elab  ; Ext body elaborated
  ; [sparrow-http-static.adb:33:10]
  ; RETURN from Media_Type_Of
  ; [sparrow-http-static.adb:34:13]
  ; IF expression (22 arm(s))
  ; -- condition of arm #1
  ; apply Ext (function)
  %t149 = getelementptr [4 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %t149, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr @.bnd2, 1
  %t152 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.151)
  %t153 = icmp ne i8 %t152, 0
  br label %Lorelse_check29
Lorelse_check29:
  br i1 %t153, label %Lorelse_done28, label %Lorelse_right27
Lorelse_right27:
  ; apply Ext (function)
  %t154 = getelementptr [3 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.155 = insertvalue {ptr, ptr} undef, ptr %t154, 0
  %fat.156 = insertvalue {ptr, ptr} %fat.data.155, ptr @.bnd3, 1
  %t157 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.156)
  %t158 = icmp ne i8 %t157, 0
  br label %Lorelse_merge30
Lorelse_merge30:
  br label %Lorelse_done28
Lorelse_done28:
  %t159 = phi i1 [ true, %Lorelse_check29 ], [ %t158, %Lorelse_merge30 ]
  %t160 = zext i1 %t159 to i8
  %t161 = icmp ne i8 %t160, 0
  br i1 %t161, label %L31, label %L32  ; IF expression condition
L31:
  %t162 = load {ptr, ptr}, ptr @sparrow__http__text_html
  br label %L33
L33:
  br label %L26
L32:
  ; -- condition of arm #2
  ; apply Ext (function)
  %t163 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.164 = insertvalue {ptr, ptr} undef, ptr %t163, 0
  %fat.165 = insertvalue {ptr, ptr} %fat.data.164, ptr @.bnd4, 1
  %t166 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.165)
  %t167 = icmp ne i8 %t166, 0
  br i1 %t167, label %L34, label %L35  ; IF expression condition
L34:
  %t168 = getelementptr [23 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.169 = insertvalue {ptr, ptr} undef, ptr %t168, 0
  %fat.170 = insertvalue {ptr, ptr} %fat.data.169, ptr @.bnd5, 1
  br label %L36
L36:
  br label %L26
L35:
  ; -- condition of arm #3
  ; apply Ext (function)
  %t171 = getelementptr [2 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd6, 1
  %t174 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.173)
  %t175 = icmp ne i8 %t174, 0
  br label %Lorelse_check39
Lorelse_check39:
  br i1 %t175, label %Lorelse_done38, label %Lorelse_right37
Lorelse_right37:
  ; apply Ext (function)
  %t176 = getelementptr [3 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.177 = insertvalue {ptr, ptr} undef, ptr %t176, 0
  %fat.178 = insertvalue {ptr, ptr} %fat.data.177, ptr @.bnd7, 1
  %t179 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.178)
  %t180 = icmp ne i8 %t179, 0
  br label %Lorelse_merge40
Lorelse_merge40:
  br label %Lorelse_done38
Lorelse_done38:
  %t181 = phi i1 [ true, %Lorelse_check39 ], [ %t180, %Lorelse_merge40 ]
  %t182 = zext i1 %t181 to i8
  %t183 = icmp ne i8 %t182, 0
  br i1 %t183, label %L41, label %L42  ; IF expression condition
L41:
  %t184 = getelementptr [30 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t184, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr @.bnd8, 1
  br label %L43
L43:
  br label %L26
L42:
  ; -- condition of arm #4
  ; apply Ext (function)
  %t187 = getelementptr [4 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.188 = insertvalue {ptr, ptr} undef, ptr %t187, 0
  %fat.189 = insertvalue {ptr, ptr} %fat.data.188, ptr @.bnd9, 1
  %t190 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.189)
  %t191 = icmp ne i8 %t190, 0
  br label %Lorelse_check46
Lorelse_check46:
  br i1 %t191, label %Lorelse_done45, label %Lorelse_right44
Lorelse_right44:
  ; apply Ext (function)
  %t192 = getelementptr [3 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.193 = insertvalue {ptr, ptr} undef, ptr %t192, 0
  %fat.194 = insertvalue {ptr, ptr} %fat.data.193, ptr @.bnd10, 1
  %t195 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.194)
  %t196 = icmp ne i8 %t195, 0
  br label %Lorelse_merge47
Lorelse_merge47:
  br label %Lorelse_done45
Lorelse_done45:
  %t197 = phi i1 [ true, %Lorelse_check46 ], [ %t196, %Lorelse_merge47 ]
  %t198 = zext i1 %t197 to i8
  %t199 = icmp ne i8 %t198, 0
  br i1 %t199, label %L48, label %L49  ; IF expression condition
L48:
  %t200 = load {ptr, ptr}, ptr @sparrow__http__application_json
  br label %L50
L50:
  br label %L26
L49:
  ; -- condition of arm #5
  ; apply Ext (function)
  %t201 = getelementptr [3 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.202 = insertvalue {ptr, ptr} undef, ptr %t201, 0
  %fat.203 = insertvalue {ptr, ptr} %fat.data.202, ptr @.bnd11, 1
  %t204 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.203)
  %t205 = icmp ne i8 %t204, 0
  br i1 %t205, label %L51, label %L52  ; IF expression condition
L51:
  %t206 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  br label %L53
L53:
  br label %L26
L52:
  ; -- condition of arm #6
  ; apply Ext (function)
  %t207 = getelementptr [3 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.208 = insertvalue {ptr, ptr} undef, ptr %t207, 0
  %fat.209 = insertvalue {ptr, ptr} %fat.data.208, ptr @.bnd12, 1
  %t210 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.209)
  %t211 = icmp ne i8 %t210, 0
  br i1 %t211, label %L54, label %L55  ; IF expression condition
L54:
  %t212 = getelementptr [23 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.213 = insertvalue {ptr, ptr} undef, ptr %t212, 0
  %fat.214 = insertvalue {ptr, ptr} %fat.data.213, ptr @.bnd13, 1
  br label %L56
L56:
  br label %L26
L55:
  ; -- condition of arm #7
  ; apply Ext (function)
  %t215 = getelementptr [3 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.216 = insertvalue {ptr, ptr} undef, ptr %t215, 0
  %fat.217 = insertvalue {ptr, ptr} %fat.data.216, ptr @.bnd14, 1
  %t218 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.217)
  %t219 = icmp ne i8 %t218, 0
  br i1 %t219, label %L57, label %L58  ; IF expression condition
L57:
  %t220 = getelementptr [15 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.221 = insertvalue {ptr, ptr} undef, ptr %t220, 0
  %fat.222 = insertvalue {ptr, ptr} %fat.data.221, ptr @.bnd15, 1
  br label %L59
L59:
  br label %L26
L58:
  ; -- condition of arm #8
  ; apply Ext (function)
  %t223 = getelementptr [3 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.224 = insertvalue {ptr, ptr} undef, ptr %t223, 0
  %fat.225 = insertvalue {ptr, ptr} %fat.data.224, ptr @.bnd16, 1
  %t226 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.225)
  %t227 = icmp ne i8 %t226, 0
  br i1 %t227, label %L60, label %L61  ; IF expression condition
L60:
  %t228 = getelementptr [13 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %t228, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr @.bnd17, 1
  br label %L62
L62:
  br label %L26
L61:
  ; -- condition of arm #9
  ; apply Ext (function)
  %t231 = getelementptr [3 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.232 = insertvalue {ptr, ptr} undef, ptr %t231, 0
  %fat.233 = insertvalue {ptr, ptr} %fat.data.232, ptr @.bnd18, 1
  %t234 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.233)
  %t235 = icmp ne i8 %t234, 0
  br i1 %t235, label %L63, label %L64  ; IF expression condition
L63:
  %t236 = getelementptr [9 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %t236, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr @.bnd19, 1
  br label %L65
L65:
  br label %L26
L64:
  ; -- condition of arm #10
  ; apply Ext (function)
  %t239 = getelementptr [3 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.240 = insertvalue {ptr, ptr} undef, ptr %t239, 0
  %fat.241 = insertvalue {ptr, ptr} %fat.data.240, ptr @.bnd20, 1
  %t242 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.241)
  %t243 = icmp ne i8 %t242, 0
  br label %Lorelse_check68
Lorelse_check68:
  br i1 %t243, label %Lorelse_done67, label %Lorelse_right66
Lorelse_right66:
  ; apply Ext (function)
  %t244 = getelementptr [4 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.245 = insertvalue {ptr, ptr} undef, ptr %t244, 0
  %fat.246 = insertvalue {ptr, ptr} %fat.data.245, ptr @.bnd21, 1
  %t247 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.246)
  %t248 = icmp ne i8 %t247, 0
  br label %Lorelse_merge69
Lorelse_merge69:
  br label %Lorelse_done67
Lorelse_done67:
  %t249 = phi i1 [ true, %Lorelse_check68 ], [ %t248, %Lorelse_merge69 ]
  %t250 = zext i1 %t249 to i8
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L70, label %L71  ; IF expression condition
L70:
  %t252 = getelementptr [10 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.253 = insertvalue {ptr, ptr} undef, ptr %t252, 0
  %fat.254 = insertvalue {ptr, ptr} %fat.data.253, ptr @.bnd22, 1
  br label %L72
L72:
  br label %L26
L71:
  ; -- condition of arm #11
  ; apply Ext (function)
  %t255 = getelementptr [3 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.256 = insertvalue {ptr, ptr} undef, ptr %t255, 0
  %fat.257 = insertvalue {ptr, ptr} %fat.data.256, ptr @.bnd23, 1
  %t258 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.257)
  %t259 = icmp ne i8 %t258, 0
  br i1 %t259, label %L73, label %L74  ; IF expression condition
L73:
  %t260 = getelementptr [9 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.261 = insertvalue {ptr, ptr} undef, ptr %t260, 0
  %fat.262 = insertvalue {ptr, ptr} %fat.data.261, ptr @.bnd24, 1
  br label %L75
L75:
  br label %L26
L74:
  ; -- condition of arm #12
  ; apply Ext (function)
  %t263 = getelementptr [4 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %t263, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr @.bnd25, 1
  %t266 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.265)
  %t267 = icmp ne i8 %t266, 0
  br i1 %t267, label %L76, label %L77  ; IF expression condition
L76:
  %t268 = getelementptr [10 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.269 = insertvalue {ptr, ptr} undef, ptr %t268, 0
  %fat.270 = insertvalue {ptr, ptr} %fat.data.269, ptr @.bnd26, 1
  br label %L78
L78:
  br label %L26
L77:
  ; -- condition of arm #13
  ; apply Ext (function)
  %t271 = getelementptr [4 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.272 = insertvalue {ptr, ptr} undef, ptr %t271, 0
  %fat.273 = insertvalue {ptr, ptr} %fat.data.272, ptr @.bnd27, 1
  %t274 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.273)
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L79, label %L80  ; IF expression condition
L79:
  %t276 = getelementptr [10 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.277 = insertvalue {ptr, ptr} undef, ptr %t276, 0
  %fat.278 = insertvalue {ptr, ptr} %fat.data.277, ptr @.bnd28, 1
  br label %L81
L81:
  br label %L26
L80:
  ; -- condition of arm #14
  ; apply Ext (function)
  %t279 = getelementptr [3 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.280 = insertvalue {ptr, ptr} undef, ptr %t279, 0
  %fat.281 = insertvalue {ptr, ptr} %fat.data.280, ptr @.bnd29, 1
  %t282 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.281)
  %t283 = icmp ne i8 %t282, 0
  br i1 %t283, label %L82, label %L83  ; IF expression condition
L82:
  %t284 = getelementptr [12 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.285 = insertvalue {ptr, ptr} undef, ptr %t284, 0
  %fat.286 = insertvalue {ptr, ptr} %fat.data.285, ptr @.bnd30, 1
  br label %L84
L84:
  br label %L26
L83:
  ; -- condition of arm #15
  ; apply Ext (function)
  %t287 = getelementptr [5 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.288 = insertvalue {ptr, ptr} undef, ptr %t287, 0
  %fat.289 = insertvalue {ptr, ptr} %fat.data.288, ptr @.bnd31, 1
  %t290 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.289)
  %t291 = icmp ne i8 %t290, 0
  br i1 %t291, label %L85, label %L86  ; IF expression condition
L85:
  %t292 = getelementptr [10 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.293 = insertvalue {ptr, ptr} undef, ptr %t292, 0
  %fat.294 = insertvalue {ptr, ptr} %fat.data.293, ptr @.bnd32, 1
  br label %L87
L87:
  br label %L26
L86:
  ; -- condition of arm #16
  ; apply Ext (function)
  %t295 = getelementptr [4 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.296 = insertvalue {ptr, ptr} undef, ptr %t295, 0
  %fat.297 = insertvalue {ptr, ptr} %fat.data.296, ptr @.bnd33, 1
  %t298 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.297)
  %t299 = icmp ne i8 %t298, 0
  br i1 %t299, label %L88, label %L89  ; IF expression condition
L88:
  %t300 = getelementptr [9 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.301 = insertvalue {ptr, ptr} undef, ptr %t300, 0
  %fat.302 = insertvalue {ptr, ptr} %fat.data.301, ptr @.bnd34, 1
  br label %L90
L90:
  br label %L26
L89:
  ; -- condition of arm #17
  ; apply Ext (function)
  %t303 = getelementptr [4 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.304 = insertvalue {ptr, ptr} undef, ptr %t303, 0
  %fat.305 = insertvalue {ptr, ptr} %fat.data.304, ptr @.bnd35, 1
  %t306 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.305)
  %t307 = icmp ne i8 %t306, 0
  br i1 %t307, label %L91, label %L92  ; IF expression condition
L91:
  %t308 = getelementptr [16 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.309 = insertvalue {ptr, ptr} undef, ptr %t308, 0
  %fat.310 = insertvalue {ptr, ptr} %fat.data.309, ptr @.bnd36, 1
  br label %L93
L93:
  br label %L26
L92:
  ; -- condition of arm #18
  ; apply Ext (function)
  %t311 = getelementptr [3 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.312 = insertvalue {ptr, ptr} undef, ptr %t311, 0
  %fat.313 = insertvalue {ptr, ptr} %fat.data.312, ptr @.bnd37, 1
  %t314 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.313)
  %t315 = icmp ne i8 %t314, 0
  br i1 %t315, label %L94, label %L95  ; IF expression condition
L94:
  %t316 = getelementptr [15 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.317 = insertvalue {ptr, ptr} undef, ptr %t316, 0
  %fat.318 = insertvalue {ptr, ptr} %fat.data.317, ptr @.bnd38, 1
  br label %L96
L96:
  br label %L26
L95:
  ; -- condition of arm #19
  ; apply Ext (function)
  %t319 = getelementptr [3 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.320 = insertvalue {ptr, ptr} undef, ptr %t319, 0
  %fat.321 = insertvalue {ptr, ptr} %fat.data.320, ptr @.bnd39, 1
  %t322 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.321)
  %t323 = icmp ne i8 %t322, 0
  br i1 %t323, label %L97, label %L98  ; IF expression condition
L97:
  %t324 = getelementptr [9 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.325 = insertvalue {ptr, ptr} undef, ptr %t324, 0
  %fat.326 = insertvalue {ptr, ptr} %fat.data.325, ptr @.bnd40, 1
  br label %L99
L99:
  br label %L26
L98:
  ; -- condition of arm #20
  ; apply Ext (function)
  %t327 = getelementptr [4 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.328 = insertvalue {ptr, ptr} undef, ptr %t327, 0
  %fat.329 = insertvalue {ptr, ptr} %fat.data.328, ptr @.bnd41, 1
  %t330 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.329)
  %t331 = icmp ne i8 %t330, 0
  br i1 %t331, label %L100, label %L101  ; IF expression condition
L100:
  %t332 = getelementptr [10 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.333 = insertvalue {ptr, ptr} undef, ptr %t332, 0
  %fat.334 = insertvalue {ptr, ptr} %fat.data.333, ptr @.bnd42, 1
  br label %L102
L102:
  br label %L26
L101:
  ; -- condition of arm #21
  ; apply Ext (function)
  %t335 = getelementptr [3 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.336 = insertvalue {ptr, ptr} undef, ptr %t335, 0
  %fat.337 = insertvalue {ptr, ptr} %fat.data.336, ptr @.bnd43, 1
  %t338 = call i8 @ext_s12500(ptr %__frame_base, {ptr, ptr} %fat.337)
  %t339 = icmp ne i8 %t338, 0
  br i1 %t339, label %L103, label %L104  ; IF expression condition
L103:
  %t340 = getelementptr [10 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.341 = insertvalue {ptr, ptr} undef, ptr %t340, 0
  %fat.342 = insertvalue {ptr, ptr} %fat.data.341, ptr @.bnd44, 1
  br label %L105
L105:
  br label %L26
L104:
  %t343 = getelementptr [24 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.344 = insertvalue {ptr, ptr} undef, ptr %t343, 0
  %fat.345 = insertvalue {ptr, ptr} %fat.data.344, ptr @.bnd45, 1
  br label %L106
L106:
  br label %L26
L26:
  %t346 = phi {ptr, ptr} [ %t162, %L33 ], [ %fat.170, %L36 ], [ %fat.186, %L43 ], [ %t200, %L50 ], [ %t206, %L53 ], [ %fat.214, %L56 ], [ %fat.222, %L59 ], [ %fat.230, %L62 ], [ %fat.238, %L65 ], [ %fat.254, %L72 ], [ %fat.262, %L75 ], [ %fat.270, %L78 ], [ %fat.278, %L81 ], [ %fat.286, %L84 ], [ %fat.294, %L87 ], [ %fat.302, %L90 ], [ %fat.310, %L93 ], [ %fat.318, %L96 ], [ %fat.326, %L99 ], [ %fat.334, %L102 ], [ %fat.342, %L105 ], [ %fat.345, %L106 ]
  %a.data.347 = extractvalue {ptr, ptr} %t346, 0
  %a.bounds.348 = extractvalue {ptr, ptr} %t346, 1
  %a1.first.addr.349 = getelementptr inbounds i32, ptr %a.bounds.348, i32 0
  %a1.first.350 = load i32, ptr %a1.first.addr.349
  %a1.last.addr.351 = getelementptr inbounds i32, ptr %a.bounds.348, i32 1
  %a1.last.352 = load i32, ptr %a1.last.addr.351
  %t353 = sext i32 %a1.first.350 to i64
  %t354 = sext i32 %a1.last.352 to i64
  %t355 = sub i64 %t354, %t353
  %t356 = add i64 %t355, 1
  %t357 = icmp sgt i64 %t353, %t354
  %t358 = select i1 %t357, i64 0, i64 %t356
  %t359 = mul i64 %t358, 1
  %a.block.bytes.360 = add i64 %t359, 8  ; bounds and elements together
  %a.bounds.361 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.360)
  %a.data.362 = getelementptr i8, ptr %a.bounds.361, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.361, ptr %a.bounds.348, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.362, ptr %a.data.347, i64 %t359, i1 false)
  %fat.data.363 = insertvalue {ptr, ptr} undef, ptr %a.data.362, 0
  %fat.364 = insertvalue {ptr, ptr} %fat.data.363, ptr %a.bounds.361, 1
  ret {ptr, ptr} %fat.364
}


; ============================================================
; FUNCTION Ext (nested)
  ; [sparrow-http-static.adb:31:10]
; ============================================================
define internal i8 @ext_s12500(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %name_s12501 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L108, label %L107, !prof !1  ; stack extent probe
L107:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L108
L108:
  %__frame.extension_s12499 = getelementptr i8, ptr %__parent_frame, i64 0
  store {ptr, ptr} %p0, ptr %name_s12501
  ; [sparrow-http-static.adb:31:84]
  ; RETURN from Ext
  ; apply Equal_Ignoring_Case (function)
  %t5 = load {ptr, ptr}, ptr %__frame.extension_s12499
  %t6 = load {ptr, ptr}, ptr %name_s12501
  %t7 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t5, {ptr, ptr} %t6)
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t7
}


; ============================================================
; FUNCTION Is_Safe_Path
  ; [sparrow-http-static.adb:63:4]
; ============================================================
define i8 @sparrow__http__static__is_safe_path_s3862502820({ptr, ptr} %p0) {
entry:
  %relative_s12502 = alloca {ptr, ptr}
  %start_s12503 = alloca i32
  %symbol__component_s12504 = alloca ptr  ; the component this iteration names
  %t42 = alloca i64  ; which component the iteration is at
  %t64 = alloca i1  ; membership choices
  %index_s12506 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %relative_s12502
  ; [sparrow-http-static.adb:64:7]
  ; VAR Start : i32
  ; [sparrow-http-static.adb:66:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %relative_s12502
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
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Lorelse_check114
Lorelse_check114:
  br i1 %t22, label %Lorelse_done113, label %Lorelse_right112
Lorelse_right112:
  %t24 = load {ptr, ptr}, ptr %relative_s12502
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = add i32 0, 2147483647  ; Last'LAST
  %t29 = icmp eq i32 %a1.last.27, %t28
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Lorelse_merge115
Lorelse_merge115:
  br label %Lorelse_done113
Lorelse_done113:
  %t32 = phi i1 [ true, %Lorelse_check114 ], [ %t31, %Lorelse_merge115 ]
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L116, label %L117  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L116:
  ; [sparrow-http-static.adb:67:10]
  ; RETURN from Is_Safe_Path
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L117:
  br label %L111
  ; -- END IF
L111:
  ; [sparrow-http-static.adb:69:7]
  ; ASSIGN Start :=
  %t37 = load {ptr, ptr}, ptr %relative_s12502
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  store i32 %a1.first.40, ptr %start_s12503  ; assignment
  ; [sparrow-http-static.adb:70:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t43 = load {ptr, ptr}, ptr %relative_s12502
  %a.data = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = sext i32 %a1.first.47 to i64
  %t51 = sext i32 %a1.last.49 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %Symbol.last = sub i64 %t55, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t55, 0
  br i1 %Symbol.none, label %L121, label %L118, !prof !5  ; -> loop.exit / loop.init
L118:
  store i64 0, ptr %t42
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L119
L119:
  %t60 = load i64, ptr %t42
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t60  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12504  ; the component this iteration names
  ; [sparrow-http-static.adb:71:10]
  ; IF statement
  ; -- evaluate condition
  %t63 = load ptr, ptr %symbol__component_s12504  ; renamed address
  %t62 = load i8, ptr %t63
  store i1 true, ptr %t64
  %t67 = zext i8 %t62 to i32
  %t68 = zext i8 0 to i32
  %t69 = zext i8 31 to i32
  %t70 = icmp sge i32 %t67, %t68
  %t71 = icmp sle i32 %t67, %t69
  %t72 = and i1 %t70, %t71
  %t73 = xor i1 %t72, 1
  %t74 = load i1, ptr %t64
  %t75 = and i1 %t74, %t73
  store i1 %t75, ptr %t64
  %t76 = load i1, ptr %t64
  br i1 %t76, label %L124, label %L123  ; try the next choice while none has matched
L124:
  %t78 = icmp eq i8 %t62, 127
  %t79 = xor i1 %t78, 1
  %t80 = load i1, ptr %t64
  %t81 = and i1 %t80, %t79
  store i1 %t81, ptr %t64
  %t82 = load i1, ptr %t64
  br i1 %t82, label %L125, label %L123  ; try the next choice while none has matched
L125:
  %t83 = add i8 0, 92
  %t84 = icmp eq i8 %t62, %t83
  %t85 = xor i1 %t84, 1
  %t86 = load i1, ptr %t64
  %t87 = and i1 %t86, %t85
  store i1 %t87, ptr %t64
  %t88 = load i1, ptr %t64
  br i1 %t88, label %L126, label %L123  ; try the next choice while none has matched
L126:
  %t89 = add i8 0, 58
  %t90 = icmp eq i8 %t62, %t89
  %t91 = xor i1 %t90, 1
  %t92 = load i1, ptr %t64
  %t93 = and i1 %t92, %t91
  store i1 %t93, ptr %t64
  br label %L123
L123:
  %t94 = load i1, ptr %t64
  %t95 = xor i1 %t94, 1
  %t96 = zext i1 %t95 to i8
  %t97 = icmp ne i8 %t96, 0
  br i1 %t97, label %L127, label %L128  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L127:
  ; [sparrow-http-static.adb:72:13]
  ; RETURN from Is_Safe_Path
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L128:
  br label %L122
  ; -- END IF
L122:
  br label %L120
L120:
  %t99 = icmp eq i64 %t60, %Symbol.last
  br i1 %t99, label %L121, label %L129  ; -> loop.exit / loop.inc
L129:
  %t100 = add nsw i64 %t60, 1
  store i64 %t100, ptr %t42
  br label %L119
L121:
  ; [sparrow-http-static.adb:78:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t101 = load {ptr, ptr}, ptr %relative_s12502
  %a.bounds.102 = extractvalue {ptr, ptr} %t101, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.104, %a1.last.106
  br i1 %Index.range.null, label %L133, label %L130, !prof !5  ; -> loop.exit / loop.init
L130:
  store i32 %a1.first.104, ptr %index_s12506
  %iteration.mark.108 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L131
L131:
  %t109 = load i32, ptr %index_s12506
  ; [sparrow-http-static.adb:79:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Relative (symbol)
  %t110 = load {ptr, ptr}, ptr %relative_s12502
  %a.data.111 = extractvalue {ptr, ptr} %t110, 0
  %a.bounds.112 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.112, i32 1
  %a1.last.116 = load i32, ptr %a1.last.addr.115
  %t117 = load i32, ptr %index_s12506
  %t118 = sext i32 %t117 to i64
  %t119 = sext i32 %a1.first.114 to i64
  %elt.offset = sub nsw i64 %t118, %t119  ; index - A'FIRST
  %a.elt.addr.121 = getelementptr inbounds i8, ptr %a.data.111, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.121  ; A (I)
  %t123 = add i8 0, 47
  %t124 = icmp eq i8 %a.elt, %t123
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br i1 %t126, label %L135, label %L136  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L135:
  ; [sparrow-http-static.adb:80:13]
  ; IF statement
  ; -- evaluate condition
  %t127 = load i32, ptr %index_s12506
  %t128 = load i32, ptr %start_s12503
  %t129 = icmp eq i32 %t127, %t128
  %t130 = zext i1 %t129 to i8
  %t131 = icmp ne i8 %t130, 0
  br label %Lorelse_check140
Lorelse_check140:
  br i1 %t131, label %Lorelse_done139, label %Lorelse_right138
Lorelse_right138:
  ; apply Relative (symbol)
  %t132 = load {ptr, ptr}, ptr %relative_s12502
  %a.data.133 = extractvalue {ptr, ptr} %t132, 0
  %a.bounds.134 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t139 = load i32, ptr %start_s12503
  %a.last = sext i32 %t139 to i64
  %t141 = sext i32 %a1.first.136 to i64
  %t142 = sext i32 %a1.last.138 to i64
  %index.offset = sub i64 %a.last, %t141  ; index - first
  %t144 = sub i64 %t142, %t141
  %t145 = add i64 %t144, 1
  %t146 = icmp slt i64 %t145, 1
  %index.room = select i1 %t146, i64 0, i64 %t145  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L141, label %L142, !prof !0
L141:
  br label %L143
L143:
  %t149 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t149)  ; index check failed
  unreachable
L142:
  %t150 = sext i32 %t139 to i64
  %t151 = sext i32 %a1.first.136 to i64
  %elt.offset.152 = sub nsw i64 %t150, %t151  ; index - A'FIRST
  %a.elt.addr.153 = getelementptr inbounds i8, ptr %a.data.133, i64 %elt.offset.152  ; &A (I)
  %a.elt.154 = load i8, ptr %a.elt.addr.153  ; A (I)
  %t155 = add i8 0, 46
  %t156 = icmp eq i8 %a.elt.154, %t155
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br label %Lorelse_merge144
Lorelse_merge144:
  br label %Lorelse_done139
Lorelse_done139:
  %t159 = phi i1 [ true, %Lorelse_check140 ], [ %t158, %Lorelse_merge144 ]
  %t160 = zext i1 %t159 to i8
  %t161 = icmp ne i8 %t160, 0
  br i1 %t161, label %L145, label %L146  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L145:
  ; [sparrow-http-static.adb:81:16]
  ; RETURN from Is_Safe_Path
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L146:
  br label %L137
  ; -- END IF
L137:
  ; [sparrow-http-static.adb:83:13]
  ; ASSIGN Start :=
  %t163 = load i32, ptr %index_s12506
  %t164 = add i32 0, 1
  %t166 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t163, i32 %t164)
  %t167 = extractvalue {i32, i1} %t166, 0
  %t168 = extractvalue {i32, i1} %t166, 1
  br i1 %t168, label %L147, label %L148, !prof !0
L147:
  br label %L143  ; arithmetic overflow
L148:
  %t172 = icmp sge i32 %t167, 1
  %t173 = icmp sle i32 %t167, 2147483647
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L150, label %L149, !prof !1
L149:
  br label %L143  ; bound check
L150:
  store i32 %t167, ptr %start_s12503  ; assignment
  br label %L134
L136:
  br label %L134
  ; -- END IF
L134:
  br label %L132
L132:
  %Index.at.last = icmp eq i32 %t109, %a1.last.106
  br i1 %Index.at.last, label %L133, label %L151  ; -> loop.exit / loop.inc
L151:
  %t176 = add nsw i32 %t109, 1
  store i32 %t176, ptr %index_s12506
  br label %L131
L133:
  ; [sparrow-http-static.adb:86:7]
  ; RETURN from Is_Safe_Path
  %t177 = load i32, ptr %start_s12503
  %t179 = load {ptr, ptr}, ptr %relative_s12502
  %a.bounds.180 = extractvalue {ptr, ptr} %t179, 1
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %t183 = icmp sle i32 %t177, %a1.last.182
  %t184 = zext i1 %t183 to i8
  %t185 = icmp ne i8 %t184, 0
  br label %Landthen_check154
Landthen_check154:
  br i1 %t185, label %Landthen_right152, label %Landthen_done153
Landthen_right152:
  ; apply Relative (symbol)
  %t186 = load {ptr, ptr}, ptr %relative_s12502
  %a.data.187 = extractvalue {ptr, ptr} %t186, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %t193 = load i32, ptr %start_s12503
  %a.last.194 = sext i32 %t193 to i64
  %t195 = sext i32 %a1.first.190 to i64
  %t196 = sext i32 %a1.last.192 to i64
  %index.offset.197 = sub i64 %a.last.194, %t195  ; index - first
  %t198 = sub i64 %t196, %t195
  %t199 = add i64 %t198, 1
  %t200 = icmp slt i64 %t199, 1
  %index.room.201 = select i1 %t200, i64 0, i64 %t199  ; the elements
  %index.outside.202 = icmp uge i64 %index.offset.197, %index.room.201
  br i1 %index.outside.202, label %L155, label %L156, !prof !0
L155:
  br label %L143  ; index check failed
L156:
  %t203 = sext i32 %t193 to i64
  %t204 = sext i32 %a1.first.190 to i64
  %elt.offset.205 = sub nsw i64 %t203, %t204  ; index - A'FIRST
  %a.elt.addr.206 = getelementptr inbounds i8, ptr %a.data.187, i64 %elt.offset.205  ; &A (I)
  %a.elt.207 = load i8, ptr %a.elt.addr.206  ; A (I)
  %t208 = add i8 0, 46
  %t209 = icmp ne i8 %a.elt.207, %t208
  %t210 = zext i1 %t209 to i8
  %t211 = icmp ne i8 %t210, 0
  br label %Landthen_merge157
Landthen_merge157:
  br label %Landthen_done153
Landthen_done153:
  %t212 = phi i1 [ false, %Landthen_check154 ], [ %t211, %Landthen_merge157 ]
  %t213 = zext i1 %t212 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t213
}


; ============================================================
; PROCEDURE Serve_File
  ; [sparrow-http-static.adb:93:4]
; ============================================================
define void @sparrow__http__static__serve_file_s3232583646(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i32 %p4) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 64, align 16
  %root_s12509 = alloca {ptr, ptr}
  %relative_s12510 = alloca {ptr, ptr}
  %max_age_s12511 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %wants_index_s12512 = alloca i8, align 4
  %name_s12513 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t137 = alloca ptr
  %ss.mark.148 = alloca { ptr, i64, i64 }
  %full_s12520 = alloca {ptr, ptr}
  %a.bounds.slot.259 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.346 = alloca { ptr, i64, i64 }
  %length_s12521 = alloca i64
  %modified_s12522 = alloca i64
  %tag_s12523 = alloca {ptr, ptr}
  %t359 = alloca i8
  %t374 = alloca i8
  %t389 = alloca i8
  %date_s12524 = alloca {ptr, ptr}
  %t466 = alloca i232, align 8  ; the result came back as a value
  %a.bounds.slot.476 = alloca [2 x i32]  ; bounds for 1 dims
  %matches_s12525 = alloca {ptr, ptr}
  %media_type_s12526 = alloca {ptr, ptr}
  %shrinks_s12527 = alloca i8, align 4
  %wanted_s12528 = alloca [17 x i8], align 8  ; record type
  %t679 = alloca i1  ; whether the elements agree
  %t744 = alloca i1  ; whether the elements agree
  %ss.mark.884 = alloca { ptr, i64, i64 }
  %asked_s12529 = alloca {ptr, ptr}
  %if_range_s12530 = alloca {ptr, ptr}
  %t916 = alloca i1  ; membership choices
  %t983 = alloca i1  ; whether the elements agree
  %t1023 = alloca i1  ; whether the elements agree
  %t1067 = alloca i136, align 8  ; the result came back as a value
  %ss.mark.1133 = alloca { ptr, i64, i64 }
  %last_s12531 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L159, label %L158, !prof !1  ; stack extent probe
L158:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L159
L159:
  ; Frame for nested function access
  %request_s12507 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s12508 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p1, ptr %t5
  store {ptr, ptr} %p2, ptr %root_s12509
  store {ptr, ptr} %p3, ptr %relative_s12510
  store i32 %p4, ptr %max_age_s12511
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-static.adb:101:7]
  ; CONST Wants_Index : i8
  %t9 = load {ptr, ptr}, ptr %relative_s12510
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
  %t21 = add i32 0, 0
  %t23 = sext i32 %t21 to i64
  %t22 = icmp eq i64 %t20, %t23
  %t24 = zext i1 %t22 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Lorelse_check162
Lorelse_check162:
  br i1 %t25, label %Lorelse_done161, label %Lorelse_right160
Lorelse_right160:
  ; apply Relative (symbol)
  %t26 = load {ptr, ptr}, ptr %relative_s12510
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t34 = load {ptr, ptr}, ptr %relative_s12510
  %a.bounds.35 = extractvalue {ptr, ptr} %t34, 1
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %a.last = sext i32 %a1.last.37 to i64
  %t39 = sext i32 %a1.first.30 to i64
  %t40 = sext i32 %a1.last.32 to i64
  %index.offset = sub i64 %a.last, %t39  ; index - first
  %t42 = sub i64 %t40, %t39
  %t43 = add i64 %t42, 1
  %t44 = icmp slt i64 %t43, 1
  %index.room = select i1 %t44, i64 0, i64 %t43  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L163, label %L164, !prof !0
L163:
  br label %L165
L165:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; index check failed
  unreachable
L164:
  %t48 = sext i32 %a1.last.37 to i64
  %t49 = sext i32 %a1.first.30 to i64
  %elt.offset = sub nsw i64 %t48, %t49  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t53 = add i8 0, 47
  %t54 = icmp eq i8 %a.elt, %t53
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Lorelse_merge166
Lorelse_merge166:
  br label %Lorelse_done161
Lorelse_done161:
  %t57 = phi i1 [ true, %Lorelse_check162 ], [ %t56, %Lorelse_merge166 ]
  %t58 = zext i1 %t57 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t58, ptr %wants_index_s12512
  ; [sparrow-http-static.adb:102:7]
  ; CONST Name : {ptr, ptr}
  ; [sparrow-http-static.adb:102:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t59 = load i8, ptr %wants_index_s12512, !range !7
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L168, label %L169  ; IF expression condition
L168:
  %t61 = load {ptr, ptr}, ptr %relative_s12510
  %t62 = getelementptr [10 x i8], ptr @.str46, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd46, 1
  %a.bounds.65 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %a.data.70 = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.71 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %a.data.76 = extractvalue {ptr, ptr} %fat, 0
  %t77 = sext i32 %a1.first.67 to i64
  %t78 = sext i32 %a1.last.69 to i64
  %t79 = sub i64 %t78, %t77
  %t80 = add i64 %t79, 1
  %t81 = icmp sgt i64 %t77, %t78
  %t82 = select i1 %t81, i64 0, i64 %t80
  %t83 = sext i32 %a1.first.73 to i64
  %t84 = sext i32 %a1.last.75 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t89 = add i64 %t82, %t88
  %t90 = icmp eq i64 %t82, 0
  %t91 = select i1 %t90, i32 %a1.first.73, i32 %a1.first.67  ; result low (null-left → right's low)
  %t92 = sext i32 %t91 to i64
  %t93 = add i64 %t92, %t89
  %t94 = sub i64 %t93, 1  ; low + total_len - 1
  %t95 = sext i32 %a1.last.75 to i64
  %t96 = select i1 %t90, i64 %t95, i64 %t94  ; result high (null-left → right's high)
  %t97 = icmp ne i64 %t89, 0
  %t99 = sext i32 2147483647 to i64
  %t100 = icmp sgt i64 %t96, %t99
  %t101 = and i1 %t100, %t97  ; upper-bound check (non-null result)
  br i1 %t101, label %L170, label %L171, !prof !0
L170:
  br label %L165  ; catenation result upper bound exceeds index subtype
L171:
  %a.block.bytes = add i64 %t89, 8  ; bounds and elements together
  %a.bounds.103 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.104 = getelementptr i8, ptr %a.bounds.103, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.104, ptr %a.data.70, i64 %t82, i1 false)
  %t105 = getelementptr i8, ptr %a.data.104, i64 %t82
  call void @llvm.memcpy.p0.p0.i64(ptr %t105, ptr %a.data.76, i64 %t88, i1 false)
  %t106 = trunc i64 %t96 to i32
  %a1.first.addr.107 = getelementptr inbounds i32, ptr %a.bounds.103, i32 0
  store i32 %t91, ptr %a1.first.addr.107
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.103, i32 1
  store i32 %t106, ptr %a1.last.addr.108
  %fat.data.109 = insertvalue {ptr, ptr} undef, ptr %a.data.104, 0
  %fat.110 = insertvalue {ptr, ptr} %fat.data.109, ptr %a.bounds.103, 1
  br label %L172
L172:
  br label %L167
L169:
  %t111 = load {ptr, ptr}, ptr %relative_s12510
  br label %L173
L173:
  br label %L167
L167:
  %t112 = phi {ptr, ptr} [ %fat.110, %L172 ], [ %t111, %L173 ]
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
  %stack.now.125 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.126 = ptrtoint ptr %stack.now.125 to i64
  %frame.reaches = sub i64 %stack.now.addr.126, %t124  ; where this frame reaches
  %stack.floor.128 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.129 = icmp ugt i64 %frame.reaches, %stack.floor.128
  br i1 %stack.fits.129, label %L175, label %L174, !prof !1  ; stack extent probe
L174:
  call void @__ada_stack_check(i64 %t124)  ; storage exhaustion check
  br label %L175
L175:
  %t130 = alloca i8, i64 %t124, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t130)
  call void @llvm.memcpy.p0.p0.i64(ptr %t130, ptr %a.data.113, i64 %t124, i1 false)
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.116, ptr %a1.first.addr.132
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.118, ptr %a1.last.addr.133
  %fat.data.134 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.135 = insertvalue {ptr, ptr} %fat.data.134, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.135, ptr %name_s12513
  store i1 true, ptr @read_s12514.elab  ; Read body elaborated
  ; -- setup exception handler for statement part
  %t136 = call ptr @__ada_master_current()
  store ptr %t136, ptr %t137
  br label %L177
L179:
  %t138 = load ptr, ptr %t137
  call void @__ada_master_unwind(ptr %t138)
  br label %L178
L177:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-http-static.adb:122:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Safe_Path (function)
  %t139 = load {ptr, ptr}, ptr %name_s12513
  %t140 = invoke i8 @sparrow__http__static__is_safe_path_s3862502820({ptr, ptr} %t139)
          to label %L182 unwind label %L180
L182:
  %t142 = icmp ne i8 %t140, 0
  %t143 = xor i1 %t142, 1
  %t141 = zext i1 %t143 to i8
  %t144 = icmp ne i8 %t141, 0
  br i1 %t144, label %L183, label %L184  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L183:
  ; [sparrow-http-static.adb:123:10]
  ; CALL Fail
  ; apply Fail (procedure)
  invoke void @sparrow__http__responses__fail_s3285478788(ptr %response_s12508, i16 404)
          to label %L185 unwind label %L180
L185:
  ; [sparrow-http-static.adb:124:10]
  ; RETURN from Serve_File
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L184:
  br label %L181
  ; -- END IF
L181:
  ; [sparrow-http-static.adb:127:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.149 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.149, ptr %ss.mark.148
  ; [sparrow-http-static.adb:128:10]
  ; CONST Full : {ptr, ptr}
  ; [sparrow-http-static.adb:128:34]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t151 = load {ptr, ptr}, ptr %root_s12509
  %a.bounds.152 = extractvalue {ptr, ptr} %t151, 1
  %a1.first.addr.153 = getelementptr inbounds i32, ptr %a.bounds.152, i32 0
  %a1.first.154 = load i32, ptr %a1.first.addr.153
  %a1.last.addr.155 = getelementptr inbounds i32, ptr %a.bounds.152, i32 1
  %a1.last.156 = load i32, ptr %a1.last.addr.155
  %t157 = sext i32 %a1.first.154 to i64
  %t158 = sext i32 %a1.last.156 to i64
  %t159 = sub i64 %t158, %t157
  %t160 = add i64 %t159, 1
  %t161 = icmp sgt i64 %t157, %t158
  %t162 = select i1 %t161, i64 0, i64 %t160
  %t163 = add i32 0, 0
  %t165 = sext i32 %t163 to i64
  %t164 = icmp eq i64 %t162, %t165
  %t166 = zext i1 %t164 to i8
  %t167 = icmp ne i8 %t166, 0
  br i1 %t167, label %L187, label %L188  ; IF expression condition
L187:
  %t168 = load {ptr, ptr}, ptr %name_s12513
  br label %L189
L189:
  br label %L186
L188:
  %t169 = load {ptr, ptr}, ptr %root_s12509
  %t170 = getelementptr [1 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.171 = insertvalue {ptr, ptr} undef, ptr %t170, 0
  %fat.172 = insertvalue {ptr, ptr} %fat.data.171, ptr @.bnd47, 1
  %t173 = load {ptr, ptr}, ptr %name_s12513
  %a.bounds.174 = extractvalue {ptr, ptr} %t169, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %a.data.179 = extractvalue {ptr, ptr} %t169, 0
  %a.bounds.180 = extractvalue {ptr, ptr} %fat.172, 1
  %a1.first.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 0
  %a1.first.182 = load i32, ptr %a1.first.addr.181
  %a1.last.addr.183 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.184 = load i32, ptr %a1.last.addr.183
  %a.data.185 = extractvalue {ptr, ptr} %fat.172, 0
  %a.bounds.186 = extractvalue {ptr, ptr} %t173, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %a.data.191 = extractvalue {ptr, ptr} %t173, 0
  %t192 = sext i32 %a1.first.176 to i64
  %t193 = sext i32 %a1.last.178 to i64
  %t194 = sub i64 %t193, %t192
  %t195 = add i64 %t194, 1
  %t196 = icmp sgt i64 %t192, %t193
  %t197 = select i1 %t196, i64 0, i64 %t195
  %t198 = sext i32 %a1.first.182 to i64
  %t199 = sext i32 %a1.last.184 to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  %t204 = add i64 %t197, %t203
  %t205 = sext i32 %a1.first.188 to i64
  %t206 = sext i32 %a1.last.190 to i64
  %t207 = sub i64 %t206, %t205
  %t208 = add i64 %t207, 1
  %t209 = icmp sgt i64 %t205, %t206
  %t210 = select i1 %t209, i64 0, i64 %t208
  %t211 = add i64 %t204, %t210
  %t212 = icmp eq i64 %t197, 0
  %t213 = select i1 %t212, i32 %a1.first.182, i32 %a1.first.176  ; result low (null-left → right's low)
  %t214 = icmp eq i64 %t204, 0
  %t215 = select i1 %t214, i32 %a1.first.188, i32 %t213  ; result low (null-left → right's low)
  %t216 = sext i32 %t215 to i64
  %t217 = add i64 %t216, %t211
  %t218 = sub i64 %t217, 1  ; low + total_len - 1
  %t219 = sext i32 %a1.last.190 to i64
  %t220 = select i1 %t214, i64 %t219, i64 %t218  ; result high (null-left → right's high)
  %t221 = icmp ne i64 %t211, 0
  %t223 = sext i32 2147483647 to i64
  %t224 = icmp sgt i64 %t220, %t223
  %t225 = and i1 %t224, %t221  ; upper-bound check (non-null result)
  br i1 %t225, label %L190, label %L191, !prof !0
L190:
  %t226 = ptrtoint ptr @__exc.constraint_error to i64
  %t227 = inttoptr i64 %t226 to ptr
  store ptr %t227, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t228 = load ptr, ptr @__pending_detail
  store ptr %t228, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L191:
  %a.block.bytes.229 = add i64 %t211, 8  ; bounds and elements together
  %a.bounds.230 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.229)
          to label %L192 unwind label %L180
L192:
  %a.data.231 = getelementptr i8, ptr %a.bounds.230, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.231, ptr %a.data.179, i64 %t197, i1 false)
  %t232 = getelementptr i8, ptr %a.data.231, i64 %t197
  call void @llvm.memcpy.p0.p0.i64(ptr %t232, ptr %a.data.185, i64 %t203, i1 false)
  %t233 = add i64 %t197, %t203  ; past operand 2
  %t234 = getelementptr i8, ptr %a.data.231, i64 %t233
  call void @llvm.memcpy.p0.p0.i64(ptr %t234, ptr %a.data.191, i64 %t210, i1 false)
  %t235 = trunc i64 %t220 to i32
  %a1.first.addr.236 = getelementptr inbounds i32, ptr %a.bounds.230, i32 0
  store i32 %t215, ptr %a1.first.addr.236
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.230, i32 1
  store i32 %t235, ptr %a1.last.addr.237
  %fat.data.238 = insertvalue {ptr, ptr} undef, ptr %a.data.231, 0
  %fat.239 = insertvalue {ptr, ptr} %fat.data.238, ptr %a.bounds.230, 1
  br label %L193
L193:
  br label %L186
L186:
  %t240 = phi {ptr, ptr} [ %t168, %L189 ], [ %fat.239, %L193 ]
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
  %stack.now.253 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.254 = ptrtoint ptr %stack.now.253 to i64
  %frame.reaches.255 = sub i64 %stack.now.addr.254, %t252  ; where this frame reaches
  %stack.floor.256 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.257 = icmp ugt i64 %frame.reaches.255, %stack.floor.256
  br i1 %stack.fits.257, label %L195, label %L194, !prof !1  ; stack extent probe
L194:
  invoke void @__ada_stack_check(i64 %t252)  ; storage exhaustion check
          to label %L196 unwind label %L180
L196:
  br label %L195
L195:
  %t258 = alloca i8, i64 %t252, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t258)
  call void @llvm.memcpy.p0.p0.i64(ptr %t258, ptr %a.data.241, i64 %t252, i1 false)
  %a1.first.addr.260 = getelementptr inbounds i32, ptr %a.bounds.slot.259, i32 0
  store i32 %a1.first.244, ptr %a1.first.addr.260
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.slot.259, i32 1
  store i32 %a1.last.246, ptr %a1.last.addr.261
  %fat.data.262 = insertvalue {ptr, ptr} undef, ptr %t258, 0
  %fat.263 = insertvalue {ptr, ptr} %fat.data.262, ptr %a.bounds.slot.259, 1
  store {ptr, ptr} %fat.263, ptr %full_s12520
  ; [sparrow-http-static.adb:130:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Exists (function)
  %t264 = load {ptr, ptr}, ptr %full_s12520
  %t265 = invoke i8 @sparrow__os__exists_s3862502820({ptr, ptr} %t264)
          to label %L198 unwind label %L180
L198:
  %t267 = icmp ne i8 %t265, 0
  %t268 = xor i1 %t267, 1
  %t266 = zext i1 %t268 to i8
  %t269 = icmp ne i8 %t266, 0
  br i1 %t269, label %L199, label %L200  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L199:
  ; [sparrow-http-static.adb:131:13]
  ; CALL Fail
  ; apply Fail (procedure)
  invoke void @sparrow__http__responses__fail_s3285478788(ptr %response_s12508, i16 404)
          to label %L201 unwind label %L180
L201:
  ; [sparrow-http-static.adb:132:13]
  ; RETURN from Serve_File
  %ss.mark.held.272 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.272)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-http-static.adb:133:10]
L200:
  ; apply Is_Directory (function)
  %t273 = load {ptr, ptr}, ptr %full_s12520
  %t274 = invoke i8 @sparrow__os__is_directory_s3862502820({ptr, ptr} %t273)
          to label %L202 unwind label %L180
L202:
  %t275 = icmp ne i8 %t274, 0
  br i1 %t275, label %L203, label %L204  ; ELSIF cond
L203:
  ; [sparrow-http-static.adb:134:13]
  ; IF statement
  ; -- evaluate condition
  %t276 = load i8, ptr %wants_index_s12512, !range !7
  %t277 = icmp ne i8 %t276, 0
  br i1 %t277, label %L206, label %L207  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L206:
  ; [sparrow-http-static.adb:135:16]
  ; CALL Fail
  ; apply Fail (procedure)
  invoke void @sparrow__http__responses__fail_s3285478788(ptr %response_s12508, i16 404)
          to label %L208 unwind label %L180
L208:
  br label %L205
L207:
  ; -- ELSE branch
  ; [sparrow-http-static.adb:137:16]
  ; CALL Redirect
  ; apply Redirect (procedure)
  ; apply Path (function)
  %t282 = invoke {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr %request_s12507)
          to label %L209 unwind label %L180
L209:
  %t283 = getelementptr [1 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.284 = insertvalue {ptr, ptr} undef, ptr %t283, 0
  %fat.285 = insertvalue {ptr, ptr} %fat.data.284, ptr @.bnd48, 1
  %a.bounds.286 = extractvalue {ptr, ptr} %t282, 1
  %a1.first.addr.287 = getelementptr inbounds i32, ptr %a.bounds.286, i32 0
  %a1.first.288 = load i32, ptr %a1.first.addr.287
  %a1.last.addr.289 = getelementptr inbounds i32, ptr %a.bounds.286, i32 1
  %a1.last.290 = load i32, ptr %a1.last.addr.289
  %a.data.291 = extractvalue {ptr, ptr} %t282, 0
  %a.bounds.292 = extractvalue {ptr, ptr} %fat.285, 1
  %a1.first.addr.293 = getelementptr inbounds i32, ptr %a.bounds.292, i32 0
  %a1.first.294 = load i32, ptr %a1.first.addr.293
  %a1.last.addr.295 = getelementptr inbounds i32, ptr %a.bounds.292, i32 1
  %a1.last.296 = load i32, ptr %a1.last.addr.295
  %a.data.297 = extractvalue {ptr, ptr} %fat.285, 0
  %t298 = sext i32 %a1.first.288 to i64
  %t299 = sext i32 %a1.last.290 to i64
  %t300 = sub i64 %t299, %t298
  %t301 = add i64 %t300, 1
  %t302 = icmp sgt i64 %t298, %t299
  %t303 = select i1 %t302, i64 0, i64 %t301
  %t304 = sext i32 %a1.first.294 to i64
  %t305 = sext i32 %a1.last.296 to i64
  %t306 = sub i64 %t305, %t304
  %t307 = add i64 %t306, 1
  %t308 = icmp sgt i64 %t304, %t305
  %t309 = select i1 %t308, i64 0, i64 %t307
  %t310 = add i64 %t303, %t309
  %t311 = icmp eq i64 %t303, 0
  %t312 = select i1 %t311, i32 %a1.first.294, i32 %a1.first.288  ; result low (null-left → right's low)
  %t313 = sext i32 %t312 to i64
  %t314 = add i64 %t313, %t310
  %t315 = sub i64 %t314, 1  ; low + total_len - 1
  %t316 = sext i32 %a1.last.296 to i64
  %t317 = select i1 %t311, i64 %t316, i64 %t315  ; result high (null-left → right's high)
  %t318 = icmp ne i64 %t310, 0
  %t320 = sext i32 2147483647 to i64
  %t321 = icmp sgt i64 %t317, %t320
  %t322 = and i1 %t321, %t318  ; upper-bound check (non-null result)
  br i1 %t322, label %L210, label %L211, !prof !0
L210:
  %t323 = ptrtoint ptr @__exc.constraint_error to i64
  %t324 = inttoptr i64 %t323 to ptr
  store ptr %t324, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t325 = load ptr, ptr @__pending_detail
  store ptr %t325, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L211:
  %a.block.bytes.326 = add i64 %t310, 8  ; bounds and elements together
  %a.bounds.327 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.326)
          to label %L212 unwind label %L180
L212:
  %a.data.328 = getelementptr i8, ptr %a.bounds.327, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.328, ptr %a.data.291, i64 %t303, i1 false)
  %t329 = getelementptr i8, ptr %a.data.328, i64 %t303
  call void @llvm.memcpy.p0.p0.i64(ptr %t329, ptr %a.data.297, i64 %t309, i1 false)
  %t330 = trunc i64 %t317 to i32
  %a1.first.addr.331 = getelementptr inbounds i32, ptr %a.bounds.327, i32 0
  store i32 %t312, ptr %a1.first.addr.331
  %a1.last.addr.332 = getelementptr inbounds i32, ptr %a.bounds.327, i32 1
  store i32 %t330, ptr %a1.last.addr.332
  %fat.data.333 = insertvalue {ptr, ptr} undef, ptr %a.data.328, 0
  %fat.334 = insertvalue {ptr, ptr} %fat.data.333, ptr %a.bounds.327, 1
  invoke void @sparrow__http__responses__redirect_s2174453284(ptr %response_s12508, {ptr, ptr} %fat.334, i16 301)
          to label %L213 unwind label %L180
L213:
  br label %L205
  ; -- END IF
L205:
  ; [sparrow-http-static.adb:139:13]
  ; RETURN from Serve_File
  %ss.mark.held.336 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.336)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #2
  ; [sparrow-http-static.adb:140:10]
L204:
  ; apply Is_File (function)
  %t337 = load {ptr, ptr}, ptr %full_s12520
  %t338 = invoke i8 @sparrow__os__is_file_s3862502820({ptr, ptr} %t337)
          to label %L214 unwind label %L180
L214:
  %t340 = icmp ne i8 %t338, 0
  %t341 = xor i1 %t340, 1
  %t339 = zext i1 %t341 to i8
  %t342 = icmp ne i8 %t339, 0
  br i1 %t342, label %L215, label %L216  ; ELSIF cond
L215:
  ; [sparrow-http-static.adb:141:13]
  ; CALL Fail
  ; apply Fail (procedure)
  invoke void @sparrow__http__responses__fail_s3285478788(ptr %response_s12508, i16 404)
          to label %L217 unwind label %L180
L217:
  ; [sparrow-http-static.adb:142:13]
  ; RETURN from Serve_File
  %ss.mark.held.345 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.345)  ; leaving every secondary stack master
  ret void
L216:
  br label %L197
  ; -- END IF
L197:
  ; [sparrow-http-static.adb:145:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.347 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.347, ptr %ss.mark.346
  ; [sparrow-http-static.adb:146:13]
  ; CONST Length : i64
  ; apply Size (function)
  %t348 = load {ptr, ptr}, ptr %full_s12520
  %t349 = invoke i64 @sparrow__os__size_s3864825756({ptr, ptr} %t348)
          to label %L218 unwind label %L180
L218:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t349, ptr %length_s12521
  ; [sparrow-http-static.adb:147:13]
  ; CONST Modified : i64
  ; apply Unix_Seconds (type conversion)
  ; apply Modified (function)
  %t350 = load {ptr, ptr}, ptr %full_s12520
  %t351 = invoke i64 @sparrow__os__modified_s3864825756({ptr, ptr} %t350)
          to label %L219 unwind label %L180
L219:
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ; bound check omitted: the operands confine the value to Unix_Seconds
  store i64 %t351, ptr %modified_s12522
  ; [sparrow-http-static.adb:148:13]
  ; CONST Tag : {ptr, ptr}
  %t352 = add i8 0, 34
  ; apply Image (function)
  %t353 = load i64, ptr %length_s12521
  %t354 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t353)
          to label %L220 unwind label %L180
L220:
  %t355 = add i8 0, 45
  ; apply Image (function)
  ; apply Long (type conversion)
  %t356 = load i64, ptr %modified_s12522
  ; bound check omitted: the operands confine the value to Long
  %t357 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t356)
          to label %L221 unwind label %L180
L221:
  %t358 = add i8 0, 34
  store i8 %t352, ptr %t359
  %fat.data.360 = insertvalue {ptr, ptr} undef, ptr %t359, 0
  %fat.361 = insertvalue {ptr, ptr} %fat.data.360, ptr @.bnd49, 1
  %a.bounds.362 = extractvalue {ptr, ptr} %fat.361, 1
  %a1.first.addr.363 = getelementptr inbounds i32, ptr %a.bounds.362, i32 0
  %a1.first.364 = load i32, ptr %a1.first.addr.363
  %a1.last.addr.365 = getelementptr inbounds i32, ptr %a.bounds.362, i32 1
  %a1.last.366 = load i32, ptr %a1.last.addr.365
  %a.data.367 = extractvalue {ptr, ptr} %fat.361, 0
  %a.bounds.368 = extractvalue {ptr, ptr} %t354, 1
  %a1.first.addr.369 = getelementptr inbounds i32, ptr %a.bounds.368, i32 0
  %a1.first.370 = load i32, ptr %a1.first.addr.369
  %a1.last.addr.371 = getelementptr inbounds i32, ptr %a.bounds.368, i32 1
  %a1.last.372 = load i32, ptr %a1.last.addr.371
  %a.data.373 = extractvalue {ptr, ptr} %t354, 0
  store i8 %t355, ptr %t374
  %fat.data.375 = insertvalue {ptr, ptr} undef, ptr %t374, 0
  %fat.376 = insertvalue {ptr, ptr} %fat.data.375, ptr @.bnd50, 1
  %a.bounds.377 = extractvalue {ptr, ptr} %fat.376, 1
  %a1.first.addr.378 = getelementptr inbounds i32, ptr %a.bounds.377, i32 0
  %a1.first.379 = load i32, ptr %a1.first.addr.378
  %a1.last.addr.380 = getelementptr inbounds i32, ptr %a.bounds.377, i32 1
  %a1.last.381 = load i32, ptr %a1.last.addr.380
  %a.data.382 = extractvalue {ptr, ptr} %fat.376, 0
  %a.bounds.383 = extractvalue {ptr, ptr} %t357, 1
  %a1.first.addr.384 = getelementptr inbounds i32, ptr %a.bounds.383, i32 0
  %a1.first.385 = load i32, ptr %a1.first.addr.384
  %a1.last.addr.386 = getelementptr inbounds i32, ptr %a.bounds.383, i32 1
  %a1.last.387 = load i32, ptr %a1.last.addr.386
  %a.data.388 = extractvalue {ptr, ptr} %t357, 0
  store i8 %t358, ptr %t389
  %fat.data.390 = insertvalue {ptr, ptr} undef, ptr %t389, 0
  %fat.391 = insertvalue {ptr, ptr} %fat.data.390, ptr @.bnd51, 1
  %a.bounds.392 = extractvalue {ptr, ptr} %fat.391, 1
  %a1.first.addr.393 = getelementptr inbounds i32, ptr %a.bounds.392, i32 0
  %a1.first.394 = load i32, ptr %a1.first.addr.393
  %a1.last.addr.395 = getelementptr inbounds i32, ptr %a.bounds.392, i32 1
  %a1.last.396 = load i32, ptr %a1.last.addr.395
  %a.data.397 = extractvalue {ptr, ptr} %fat.391, 0
  %t398 = sext i32 %a1.first.364 to i64
  %t399 = sext i32 %a1.last.366 to i64
  %t400 = sub i64 %t399, %t398
  %t401 = add i64 %t400, 1
  %t402 = icmp sgt i64 %t398, %t399
  %t403 = select i1 %t402, i64 0, i64 %t401
  %t404 = sext i32 %a1.first.370 to i64
  %t405 = sext i32 %a1.last.372 to i64
  %t406 = sub i64 %t405, %t404
  %t407 = add i64 %t406, 1
  %t408 = icmp sgt i64 %t404, %t405
  %t409 = select i1 %t408, i64 0, i64 %t407
  %t410 = add i64 %t403, %t409
  %t411 = sext i32 %a1.first.379 to i64
  %t412 = sext i32 %a1.last.381 to i64
  %t413 = sub i64 %t412, %t411
  %t414 = add i64 %t413, 1
  %t415 = icmp sgt i64 %t411, %t412
  %t416 = select i1 %t415, i64 0, i64 %t414
  %t417 = add i64 %t410, %t416
  %t418 = sext i32 %a1.first.385 to i64
  %t419 = sext i32 %a1.last.387 to i64
  %t420 = sub i64 %t419, %t418
  %t421 = add i64 %t420, 1
  %t422 = icmp sgt i64 %t418, %t419
  %t423 = select i1 %t422, i64 0, i64 %t421
  %t424 = add i64 %t417, %t423
  %t425 = sext i32 %a1.first.394 to i64
  %t426 = sext i32 %a1.last.396 to i64
  %t427 = sub i64 %t426, %t425
  %t428 = add i64 %t427, 1
  %t429 = icmp sgt i64 %t425, %t426
  %t430 = select i1 %t429, i64 0, i64 %t428
  %t431 = add i64 %t424, %t430
  %t433 = sext i32 1 to i64
  %t434 = add i64 %t433, %t431
  %t435 = sub i64 %t434, 1  ; low + total_len - 1
  %t436 = icmp ne i64 %t431, 0
  %t438 = sext i32 2147483647 to i64
  %t439 = icmp sgt i64 %t435, %t438
  %t440 = and i1 %t439, %t436  ; upper-bound check (non-null result)
  br i1 %t440, label %L222, label %L223, !prof !0
L222:
  %t441 = ptrtoint ptr @__exc.constraint_error to i64
  %t442 = inttoptr i64 %t441 to ptr
  store ptr %t442, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t443 = load ptr, ptr @__pending_detail
  store ptr %t443, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L223:
  %a.block.bytes.444 = add i64 %t431, 8  ; bounds and elements together
  %stack.now.445 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.446 = ptrtoint ptr %stack.now.445 to i64
  %frame.reaches.447 = sub i64 %stack.now.addr.446, %a.block.bytes.444  ; where this frame reaches
  %stack.floor.448 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.449 = icmp ugt i64 %frame.reaches.447, %stack.floor.448
  br i1 %stack.fits.449, label %L225, label %L224, !prof !1  ; stack extent probe
L224:
  invoke void @__ada_stack_check(i64 %a.block.bytes.444)  ; storage exhaustion check
          to label %L226 unwind label %L180
L226:
  br label %L225
L225:
  %t450 = alloca i8, i64 %a.block.bytes.444, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t450)
  %a.data.451 = getelementptr i8, ptr %t450, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.451, ptr %a.data.367, i64 %t403, i1 false)
  %t452 = getelementptr i8, ptr %a.data.451, i64 %t403
  call void @llvm.memcpy.p0.p0.i64(ptr %t452, ptr %a.data.373, i64 %t409, i1 false)
  %t453 = add i64 %t403, %t409  ; past operand 2
  %t454 = getelementptr i8, ptr %a.data.451, i64 %t453
  call void @llvm.memcpy.p0.p0.i64(ptr %t454, ptr %a.data.382, i64 %t416, i1 false)
  %t455 = add i64 %t453, %t416  ; past operand 3
  %t456 = getelementptr i8, ptr %a.data.451, i64 %t455
  call void @llvm.memcpy.p0.p0.i64(ptr %t456, ptr %a.data.388, i64 %t423, i1 false)
  %t457 = add i64 %t455, %t423  ; past operand 4
  %t458 = getelementptr i8, ptr %a.data.451, i64 %t457
  call void @llvm.memcpy.p0.p0.i64(ptr %t458, ptr %a.data.397, i64 %t430, i1 false)
  %t459 = trunc i64 %t435 to i32
  %a1.first.addr.460 = getelementptr inbounds i32, ptr %t450, i32 0
  store i32 1, ptr %a1.first.addr.460
  %a1.last.addr.461 = getelementptr inbounds i32, ptr %t450, i32 1
  store i32 %t459, ptr %a1.last.addr.461
  %fat.data.462 = insertvalue {ptr, ptr} undef, ptr %a.data.451, 0
  %fat.463 = insertvalue {ptr, ptr} %fat.data.462, ptr %t450, 1
  store {ptr, ptr} %fat.463, ptr %tag_s12523  ; the object IS the result
  ; [sparrow-http-static.adb:149:13]
  ; CONST Date : {ptr, ptr}
  ; apply Http_Date (function)
  %t464 = load i64, ptr %modified_s12522
  %t465 = invoke i232 @sparrow__times__http_date_s3849867844(i64 %t464)
          to label %L227 unwind label %L180
L227:
  store i232 %t465, ptr %t466, align 8
  %stack.now.470 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.471 = ptrtoint ptr %stack.now.470 to i64
  %frame.reaches.472 = sub i64 %stack.now.addr.471, 29  ; where this frame reaches
  %stack.floor.473 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.474 = icmp ugt i64 %frame.reaches.472, %stack.floor.473
  br i1 %stack.fits.474, label %L229, label %L228, !prof !1  ; stack extent probe
L228:
  invoke void @__ada_stack_check(i64 29)  ; storage exhaustion check
          to label %L230 unwind label %L180
L230:
  br label %L229
L229:
  %t475 = alloca i8, i64 29, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t475)
  call void @llvm.memcpy.p0.p0.i64(ptr %t475, ptr %t466, i64 29, i1 false)
  %a1.first.addr.477 = getelementptr inbounds i32, ptr %a.bounds.slot.476, i32 0
  store i32 1, ptr %a1.first.addr.477
  %a1.last.addr.478 = getelementptr inbounds i32, ptr %a.bounds.slot.476, i32 1
  store i32 29, ptr %a1.last.addr.478
  %fat.data.479 = insertvalue {ptr, ptr} undef, ptr %t475, 0
  %fat.480 = insertvalue {ptr, ptr} %fat.data.479, ptr %a.bounds.slot.476, 1
  store {ptr, ptr} %fat.480, ptr %date_s12524
  ; [sparrow-http-static.adb:150:13]
  ; CONST Matches : {ptr, ptr}
  ; apply Header (function)
  %t482 = getelementptr [13 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.483 = insertvalue {ptr, ptr} undef, ptr %t482, 0
  %fat.484 = insertvalue {ptr, ptr} %fat.data.483, ptr @.bnd52, 1
  %t485 = invoke {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12507, {ptr, ptr} %fat.484)
          to label %L231 unwind label %L180
L231:
  store {ptr, ptr} %t485, ptr %matches_s12525  ; the object IS the result
  ; [sparrow-http-static.adb:151:13]
  ; CONST Media_Type : {ptr, ptr}
  ; apply Media_Type_Of (function)
  %t486 = load {ptr, ptr}, ptr %name_s12513
  %t487 = invoke {ptr, ptr} @sparrow__http__static__media_type_of_s2511072277({ptr, ptr} %t486)
          to label %L232 unwind label %L180
L232:
  store {ptr, ptr} %t487, ptr %media_type_s12526  ; the object IS the result
  ; [sparrow-http-static.adb:152:13]
  ; CONST Shrinks : i8
  ; apply Compressible (function)
  %t488 = load {ptr, ptr}, ptr %media_type_s12526
  %t489 = invoke i8 @sparrow__http__compression__compressible_s3862502820({ptr, ptr} %t488)
          to label %L233 unwind label %L180
L233:
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t489, ptr %shrinks_s12527
  ; [sparrow-http-static.adb:153:13]
  ; VAR Wanted : ptr
  %t490 = getelementptr i8, ptr %wanted_s12528, i64 0
  call void @llvm.memset.p0.i64(ptr %t490, i8 0, i64 17, i1 false)  ; cleared
  %t491 = getelementptr i8, ptr %wanted_s12528, i64 0
  %t493 = getelementptr i8, ptr %t491, i64 0  ; Kind default
  store i8 0, ptr %t493
  %t494 = add i32 0, 0
  %t497 = sext i32 %t494 to i64
  %t498 = sext i32 0 to i64
  %t499 = icmp sge i64 %t497, %t498
  %t500 = icmp sle i64 %t497, 4611686018427387904
  %t501 = and i1 %t499, %t500
  br i1 %t501, label %L235, label %L234, !prof !1
L234:
  %t502 = ptrtoint ptr @__exc.constraint_error to i64
  %t503 = inttoptr i64 %t502 to ptr
  store ptr %t503, ptr @__current_exception  ; bound check
  %t504 = load ptr, ptr @__pending_detail
  store ptr %t504, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L235:
  %t505 = getelementptr i8, ptr %t491, i64 1  ; First default
  %t506 = sext i32 %t494 to i64
  store i64 %t506, ptr %t505
  %t507 = add i32 0, 0
  %t510 = sext i32 %t507 to i64
  %t511 = sext i32 0 to i64
  %t512 = icmp sge i64 %t510, %t511
  %t513 = icmp sle i64 %t510, 4611686018427387904
  %t514 = and i1 %t512, %t513
  br i1 %t514, label %L237, label %L236, !prof !1
L236:
  %t515 = ptrtoint ptr @__exc.constraint_error to i64
  %t516 = inttoptr i64 %t515 to ptr
  store ptr %t516, ptr @__current_exception  ; bound check
  %t517 = load ptr, ptr @__pending_detail
  store ptr %t517, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L237:
  %t518 = getelementptr i8, ptr %t491, i64 9  ; Last default
  %t519 = sext i32 %t507 to i64
  store i64 %t519, ptr %t518
  ; [sparrow-http-static.adb:155:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t521 = getelementptr [4 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.522 = insertvalue {ptr, ptr} undef, ptr %t521, 0
  %fat.523 = insertvalue {ptr, ptr} %fat.data.522, ptr @.bnd53, 1
  %t524 = load {ptr, ptr}, ptr %tag_s12523
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.523, {ptr, ptr} %t524)
          to label %L238 unwind label %L180
L238:
  ; [sparrow-http-static.adb:156:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t526 = getelementptr [13 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.527 = insertvalue {ptr, ptr} undef, ptr %t526, 0
  %fat.528 = insertvalue {ptr, ptr} %fat.data.527, ptr @.bnd54, 1
  %t529 = load {ptr, ptr}, ptr %date_s12524
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.528, {ptr, ptr} %t529)
          to label %L239 unwind label %L180
L239:
  ; [sparrow-http-static.adb:157:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t531 = getelementptr [13 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.532 = insertvalue {ptr, ptr} undef, ptr %t531, 0
  %fat.533 = insertvalue {ptr, ptr} %fat.data.532, ptr @.bnd55, 1
  ; [sparrow-http-static.adb:159:17]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t534 = load i32, ptr %max_age_s12511
  %t535 = add i32 0, 0
  %t536 = icmp eq i32 %t534, %t535
  %t537 = zext i1 %t536 to i8
  %t538 = icmp ne i8 %t537, 0
  br i1 %t538, label %L241, label %L242  ; IF expression condition
L241:
  %t539 = getelementptr [8 x i8], ptr @.str53, i64 0, i64 0
  %fat.data.540 = insertvalue {ptr, ptr} undef, ptr %t539, 0
  %fat.541 = insertvalue {ptr, ptr} %fat.data.540, ptr @.bnd56, 1
  br label %L243
L243:
  br label %L240
L242:
  %t542 = getelementptr [16 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.543 = insertvalue {ptr, ptr} undef, ptr %t542, 0
  %fat.544 = insertvalue {ptr, ptr} %fat.data.543, ptr @.bnd57, 1
  ; apply Image (function)
  ; apply Long (type conversion)
  %t545 = load i32, ptr %max_age_s12511
  %t546 = sext i32 %t545 to i64
  %t547 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t546)
          to label %L244 unwind label %L180
L244:
  %a.bounds.548 = extractvalue {ptr, ptr} %fat.544, 1
  %a1.first.addr.549 = getelementptr inbounds i32, ptr %a.bounds.548, i32 0
  %a1.first.550 = load i32, ptr %a1.first.addr.549
  %a1.last.addr.551 = getelementptr inbounds i32, ptr %a.bounds.548, i32 1
  %a1.last.552 = load i32, ptr %a1.last.addr.551
  %a.data.553 = extractvalue {ptr, ptr} %fat.544, 0
  %a.bounds.554 = extractvalue {ptr, ptr} %t547, 1
  %a1.first.addr.555 = getelementptr inbounds i32, ptr %a.bounds.554, i32 0
  %a1.first.556 = load i32, ptr %a1.first.addr.555
  %a1.last.addr.557 = getelementptr inbounds i32, ptr %a.bounds.554, i32 1
  %a1.last.558 = load i32, ptr %a1.last.addr.557
  %a.data.559 = extractvalue {ptr, ptr} %t547, 0
  %t560 = sext i32 %a1.first.550 to i64
  %t561 = sext i32 %a1.last.552 to i64
  %t562 = sub i64 %t561, %t560
  %t563 = add i64 %t562, 1
  %t564 = icmp sgt i64 %t560, %t561
  %t565 = select i1 %t564, i64 0, i64 %t563
  %t566 = sext i32 %a1.first.556 to i64
  %t567 = sext i32 %a1.last.558 to i64
  %t568 = sub i64 %t567, %t566
  %t569 = add i64 %t568, 1
  %t570 = icmp sgt i64 %t566, %t567
  %t571 = select i1 %t570, i64 0, i64 %t569
  %t572 = add i64 %t565, %t571
  %t573 = icmp eq i64 %t565, 0
  %t574 = select i1 %t573, i32 %a1.first.556, i32 %a1.first.550  ; result low (null-left → right's low)
  %t575 = sext i32 %t574 to i64
  %t576 = add i64 %t575, %t572
  %t577 = sub i64 %t576, 1  ; low + total_len - 1
  %t578 = sext i32 %a1.last.558 to i64
  %t579 = select i1 %t573, i64 %t578, i64 %t577  ; result high (null-left → right's high)
  %t580 = icmp ne i64 %t572, 0
  %t582 = sext i32 2147483647 to i64
  %t583 = icmp sgt i64 %t579, %t582
  %t584 = and i1 %t583, %t580  ; upper-bound check (non-null result)
  br i1 %t584, label %L245, label %L246, !prof !0
L245:
  %t585 = ptrtoint ptr @__exc.constraint_error to i64
  %t586 = inttoptr i64 %t585 to ptr
  store ptr %t586, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t587 = load ptr, ptr @__pending_detail
  store ptr %t587, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L246:
  %a.block.bytes.588 = add i64 %t572, 8  ; bounds and elements together
  %a.bounds.589 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.588)
          to label %L247 unwind label %L180
L247:
  %a.data.590 = getelementptr i8, ptr %a.bounds.589, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.590, ptr %a.data.553, i64 %t565, i1 false)
  %t591 = getelementptr i8, ptr %a.data.590, i64 %t565
  call void @llvm.memcpy.p0.p0.i64(ptr %t591, ptr %a.data.559, i64 %t571, i1 false)
  %t592 = trunc i64 %t579 to i32
  %a1.first.addr.593 = getelementptr inbounds i32, ptr %a.bounds.589, i32 0
  store i32 %t574, ptr %a1.first.addr.593
  %a1.last.addr.594 = getelementptr inbounds i32, ptr %a.bounds.589, i32 1
  store i32 %t592, ptr %a1.last.addr.594
  %fat.data.595 = insertvalue {ptr, ptr} undef, ptr %a.data.590, 0
  %fat.596 = insertvalue {ptr, ptr} %fat.data.595, ptr %a.bounds.589, 1
  br label %L248
L248:
  br label %L240
L240:
  %t597 = phi {ptr, ptr} [ %fat.541, %L243 ], [ %fat.596, %L248 ]
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.533, {ptr, ptr} %t597)
          to label %L249 unwind label %L180
L249:
  ; [sparrow-http-static.adb:160:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t599 = getelementptr [22 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.600 = insertvalue {ptr, ptr} undef, ptr %t599, 0
  %fat.601 = insertvalue {ptr, ptr} %fat.data.600, ptr @.bnd58, 1
  %t602 = getelementptr [7 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.603 = insertvalue {ptr, ptr} undef, ptr %t602, 0
  %fat.604 = insertvalue {ptr, ptr} %fat.data.603, ptr @.bnd59, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.601, {ptr, ptr} %fat.604)
          to label %L250 unwind label %L180
L250:
  ; [sparrow-http-static.adb:161:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t606 = getelementptr [13 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.607 = insertvalue {ptr, ptr} undef, ptr %t606, 0
  %fat.608 = insertvalue {ptr, ptr} %fat.data.607, ptr @.bnd60, 1
  %t609 = getelementptr [5 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.610 = insertvalue {ptr, ptr} undef, ptr %t609, 0
  %fat.611 = insertvalue {ptr, ptr} %fat.data.610, ptr @.bnd61, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.608, {ptr, ptr} %fat.611)
          to label %L251 unwind label %L180
L251:
  ; [sparrow-http-static.adb:162:13]
  ; IF statement
  ; -- evaluate condition
  %t612 = load i8, ptr %shrinks_s12527, !range !7
  %t613 = icmp ne i8 %t612, 0
  br i1 %t613, label %L253, label %L254  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L253:
  ; [sparrow-http-static.adb:163:16]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t615 = getelementptr [4 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.616 = insertvalue {ptr, ptr} undef, ptr %t615, 0
  %fat.617 = insertvalue {ptr, ptr} %fat.data.616, ptr @.bnd62, 1
  %t618 = getelementptr [15 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.619 = insertvalue {ptr, ptr} undef, ptr %t618, 0
  %fat.620 = insertvalue {ptr, ptr} %fat.data.619, ptr @.bnd63, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.617, {ptr, ptr} %fat.620)
          to label %L255 unwind label %L180
L255:
  br label %L252
L254:
  br label %L252
  ; -- END IF
L252:
  ; [sparrow-http-static.adb:167:13]
  ; IF statement
  ; -- evaluate condition
  %t622 = load {ptr, ptr}, ptr %matches_s12525
  %a.bounds.623 = extractvalue {ptr, ptr} %t622, 1
  %a1.first.addr.624 = getelementptr inbounds i32, ptr %a.bounds.623, i32 0
  %a1.first.625 = load i32, ptr %a1.first.addr.624
  %a1.last.addr.626 = getelementptr inbounds i32, ptr %a.bounds.623, i32 1
  %a1.last.627 = load i32, ptr %a1.last.addr.626
  %t628 = sext i32 %a1.first.625 to i64
  %t629 = sext i32 %a1.last.627 to i64
  %t630 = sub i64 %t629, %t628
  %t631 = add i64 %t630, 1
  %t632 = icmp sgt i64 %t628, %t629
  %t633 = select i1 %t632, i64 0, i64 %t631
  %t634 = add i32 0, 0
  %t636 = sext i32 %t634 to i64
  %t635 = icmp sgt i64 %t633, %t636
  %t637 = zext i1 %t635 to i8
  %t638 = icmp ne i8 %t637, 0
  br label %Landthen_check259
Landthen_check259:
  br i1 %t638, label %Landthen_right257, label %Landthen_done258
Landthen_right257:
  ; apply Index (function)
  %t639 = load {ptr, ptr}, ptr %matches_s12525
  %t640 = load {ptr, ptr}, ptr %tag_s12523
  %t642 = invoke i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t639, {ptr, ptr} %t640, i8 0)
          to label %L260 unwind label %L180
L260:
  %t643 = add i32 0, 0
  %t644 = icmp sgt i32 %t642, %t643
  %t645 = zext i1 %t644 to i8
  %t646 = icmp ne i8 %t645, 0
  br label %Lorelse_check263
Lorelse_check263:
  br i1 %t646, label %Lorelse_done262, label %Lorelse_right261
Lorelse_right261:
  %t647 = load {ptr, ptr}, ptr %matches_s12525
  %t648 = getelementptr [1 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.649 = insertvalue {ptr, ptr} undef, ptr %t648, 0
  %fat.650 = insertvalue {ptr, ptr} %fat.data.649, ptr @.bnd64, 1
  %a.bounds.651 = extractvalue {ptr, ptr} %t647, 1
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
  %a.bounds.662 = extractvalue {ptr, ptr} %fat.650, 1
  %a1.first.addr.663 = getelementptr inbounds i32, ptr %a.bounds.662, i32 0
  %a1.first.664 = load i32, ptr %a1.first.addr.663
  %a1.last.addr.665 = getelementptr inbounds i32, ptr %a.bounds.662, i32 1
  %a1.last.666 = load i32, ptr %a1.last.addr.665
  %t667 = sext i32 %a1.first.664 to i64
  %t668 = sext i32 %a1.last.666 to i64
  %t669 = sub i64 %t668, %t667
  %t670 = add i64 %t669, 1
  %t671 = icmp sgt i64 %t667, %t668
  %t672 = select i1 %t671, i64 0, i64 %t670
  %t673 = icmp eq i64 %t661, %t672
  %a.data.674 = extractvalue {ptr, ptr} %t647, 0
  %a.data.675 = extractvalue {ptr, ptr} %fat.650, 0
  %t676 = icmp eq i64 %t661, 0
  %t677 = icmp eq i64 %t672, 0
  %t678 = and i1 %t676, %t677
  store i1 %t673, ptr %t679
  br i1 %t673, label %L264, label %L265
L264:
  %t680 = invoke i32 @memcmp (ptr %a.data.674, ptr %a.data.675, i64 %t661)
          to label %L266 unwind label %L180
L266:
  %t681 = icmp eq i32 %t680, 0
  store i1 %t681, ptr %t679
  br label %L265
L265:
  %t682 = load i1, ptr %t679
  %t683 = or i1 %t678, %t682
  %t684 = zext i1 %t683 to i8
  %t685 = icmp ne i8 %t684, 0
  br label %Lorelse_merge267
Lorelse_merge267:
  br label %Lorelse_done262
Lorelse_done262:
  %t686 = phi i1 [ true, %Lorelse_check263 ], [ %t685, %Lorelse_merge267 ]
  %t687 = zext i1 %t686 to i8
  %t688 = icmp ne i8 %t687, 0
  br label %Landthen_merge268
Landthen_merge268:
  br label %Landthen_done258
Landthen_done258:
  %t689 = phi i1 [ false, %Landthen_check259 ], [ %t688, %Landthen_merge268 ]
  %t690 = zext i1 %t689 to i8
  %t691 = icmp ne i8 %t690, 0
  br label %Lorelse_check271
Lorelse_check271:
  br i1 %t691, label %Lorelse_done270, label %Lorelse_right269
Lorelse_right269:
  %t693 = load {ptr, ptr}, ptr %matches_s12525
  %a.bounds.694 = extractvalue {ptr, ptr} %t693, 1
  %a1.first.addr.695 = getelementptr inbounds i32, ptr %a.bounds.694, i32 0
  %a1.first.696 = load i32, ptr %a1.first.addr.695
  %a1.last.addr.697 = getelementptr inbounds i32, ptr %a.bounds.694, i32 1
  %a1.last.698 = load i32, ptr %a1.last.addr.697
  %t699 = sext i32 %a1.first.696 to i64
  %t700 = sext i32 %a1.last.698 to i64
  %t701 = sub i64 %t700, %t699
  %t702 = add i64 %t701, 1
  %t703 = icmp sgt i64 %t699, %t700
  %t704 = select i1 %t703, i64 0, i64 %t702
  %t705 = add i32 0, 0
  %t707 = sext i32 %t705 to i64
  %t706 = icmp eq i64 %t704, %t707
  %t708 = zext i1 %t706 to i8
  %t709 = icmp ne i8 %t708, 0
  br label %Landthen_check274
Landthen_check274:
  br i1 %t709, label %Landthen_right272, label %Landthen_done273
Landthen_right272:
  ; apply Header (function)
  %t711 = getelementptr [17 x i8], ptr @.str62, i64 0, i64 0
  %fat.data.712 = insertvalue {ptr, ptr} undef, ptr %t711, 0
  %fat.713 = insertvalue {ptr, ptr} %fat.data.712, ptr @.bnd65, 1
  %t714 = invoke {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12507, {ptr, ptr} %fat.713)
          to label %L275 unwind label %L180
L275:
  %t715 = load {ptr, ptr}, ptr %date_s12524
  %a.bounds.716 = extractvalue {ptr, ptr} %t714, 1
  %a1.first.addr.717 = getelementptr inbounds i32, ptr %a.bounds.716, i32 0
  %a1.first.718 = load i32, ptr %a1.first.addr.717
  %a1.last.addr.719 = getelementptr inbounds i32, ptr %a.bounds.716, i32 1
  %a1.last.720 = load i32, ptr %a1.last.addr.719
  %t721 = sext i32 %a1.first.718 to i64
  %t722 = sext i32 %a1.last.720 to i64
  %t723 = sub i64 %t722, %t721
  %t724 = add i64 %t723, 1
  %t725 = icmp sgt i64 %t721, %t722
  %t726 = select i1 %t725, i64 0, i64 %t724
  %a.bounds.727 = extractvalue {ptr, ptr} %t715, 1
  %a1.first.addr.728 = getelementptr inbounds i32, ptr %a.bounds.727, i32 0
  %a1.first.729 = load i32, ptr %a1.first.addr.728
  %a1.last.addr.730 = getelementptr inbounds i32, ptr %a.bounds.727, i32 1
  %a1.last.731 = load i32, ptr %a1.last.addr.730
  %t732 = sext i32 %a1.first.729 to i64
  %t733 = sext i32 %a1.last.731 to i64
  %t734 = sub i64 %t733, %t732
  %t735 = add i64 %t734, 1
  %t736 = icmp sgt i64 %t732, %t733
  %t737 = select i1 %t736, i64 0, i64 %t735
  %t738 = icmp eq i64 %t726, %t737
  %a.data.739 = extractvalue {ptr, ptr} %t714, 0
  %a.data.740 = extractvalue {ptr, ptr} %t715, 0
  %t741 = icmp eq i64 %t726, 0
  %t742 = icmp eq i64 %t737, 0
  %t743 = and i1 %t741, %t742
  store i1 %t738, ptr %t744
  br i1 %t738, label %L276, label %L277
L276:
  %t745 = invoke i32 @memcmp (ptr %a.data.739, ptr %a.data.740, i64 %t726)
          to label %L278 unwind label %L180
L278:
  %t746 = icmp eq i32 %t745, 0
  store i1 %t746, ptr %t744
  br label %L277
L277:
  %t747 = load i1, ptr %t744
  %t748 = or i1 %t743, %t747
  %t749 = zext i1 %t748 to i8
  %t750 = icmp ne i8 %t749, 0
  br label %Landthen_merge279
Landthen_merge279:
  br label %Landthen_done273
Landthen_done273:
  %t751 = phi i1 [ false, %Landthen_check274 ], [ %t750, %Landthen_merge279 ]
  %t752 = zext i1 %t751 to i8
  %t753 = icmp ne i8 %t752, 0
  br label %Lorelse_merge280
Lorelse_merge280:
  br label %Lorelse_done270
Lorelse_done270:
  %t754 = phi i1 [ true, %Lorelse_check271 ], [ %t753, %Lorelse_merge280 ]
  %t755 = zext i1 %t754 to i8
  %t756 = icmp ne i8 %t755, 0
  br i1 %t756, label %L281, label %L282  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L281:
  ; [sparrow-http-static.adb:170:16]
  ; ASSIGN .Status :=
  %t758 = getelementptr i8, ptr %response_s12508, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 304, ptr %t758  ; assignment
  ; [sparrow-http-static.adb:171:16]
  ; CALL Clear
  ; apply Clear (procedure)
  %t761 = getelementptr i8, ptr %response_s12508, i64 23  ; field
  invoke void @sparrow__buffers__clear_s2642611327(ptr %t761)
          to label %L283 unwind label %L180
L283:
  ; [sparrow-http-static.adb:172:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Index (function)
  %t762 = load {ptr, ptr}, ptr %matches_s12525
  %t763 = getelementptr [2 x i8], ptr @.str63, i64 0, i64 0
  %fat.data.764 = insertvalue {ptr, ptr} undef, ptr %t763, 0
  %fat.765 = insertvalue {ptr, ptr} %fat.data.764, ptr @.bnd66, 1
  %t766 = load {ptr, ptr}, ptr %tag_s12523
  %a.bounds.767 = extractvalue {ptr, ptr} %fat.765, 1
  %a1.first.addr.768 = getelementptr inbounds i32, ptr %a.bounds.767, i32 0
  %a1.first.769 = load i32, ptr %a1.first.addr.768
  %a1.last.addr.770 = getelementptr inbounds i32, ptr %a.bounds.767, i32 1
  %a1.last.771 = load i32, ptr %a1.last.addr.770
  %a.data.772 = extractvalue {ptr, ptr} %fat.765, 0
  %a.bounds.773 = extractvalue {ptr, ptr} %t766, 1
  %a1.first.addr.774 = getelementptr inbounds i32, ptr %a.bounds.773, i32 0
  %a1.first.775 = load i32, ptr %a1.first.addr.774
  %a1.last.addr.776 = getelementptr inbounds i32, ptr %a.bounds.773, i32 1
  %a1.last.777 = load i32, ptr %a1.last.addr.776
  %a.data.778 = extractvalue {ptr, ptr} %t766, 0
  %t779 = sext i32 %a1.first.769 to i64
  %t780 = sext i32 %a1.last.771 to i64
  %t781 = sub i64 %t780, %t779
  %t782 = add i64 %t781, 1
  %t783 = icmp sgt i64 %t779, %t780
  %t784 = select i1 %t783, i64 0, i64 %t782
  %t785 = sext i32 %a1.first.775 to i64
  %t786 = sext i32 %a1.last.777 to i64
  %t787 = sub i64 %t786, %t785
  %t788 = add i64 %t787, 1
  %t789 = icmp sgt i64 %t785, %t786
  %t790 = select i1 %t789, i64 0, i64 %t788
  %t791 = add i64 %t784, %t790
  %t792 = icmp eq i64 %t784, 0
  %t793 = select i1 %t792, i32 %a1.first.775, i32 %a1.first.769  ; result low (null-left → right's low)
  %t794 = sext i32 %t793 to i64
  %t795 = add i64 %t794, %t791
  %t796 = sub i64 %t795, 1  ; low + total_len - 1
  %t797 = sext i32 %a1.last.777 to i64
  %t798 = select i1 %t792, i64 %t797, i64 %t796  ; result high (null-left → right's high)
  %t799 = icmp ne i64 %t791, 0
  %t801 = sext i32 2147483647 to i64
  %t802 = icmp sgt i64 %t798, %t801
  %t803 = and i1 %t802, %t799  ; upper-bound check (non-null result)
  br i1 %t803, label %L285, label %L286, !prof !0
L285:
  %t804 = ptrtoint ptr @__exc.constraint_error to i64
  %t805 = inttoptr i64 %t804 to ptr
  store ptr %t805, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t806 = load ptr, ptr @__pending_detail
  store ptr %t806, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L286:
  %a.block.bytes.807 = add i64 %t791, 8  ; bounds and elements together
  %a.bounds.808 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.807)
          to label %L287 unwind label %L180
L287:
  %a.data.809 = getelementptr i8, ptr %a.bounds.808, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.809, ptr %a.data.772, i64 %t784, i1 false)
  %t810 = getelementptr i8, ptr %a.data.809, i64 %t784
  call void @llvm.memcpy.p0.p0.i64(ptr %t810, ptr %a.data.778, i64 %t790, i1 false)
  %t811 = trunc i64 %t798 to i32
  %a1.first.addr.812 = getelementptr inbounds i32, ptr %a.bounds.808, i32 0
  store i32 %t793, ptr %a1.first.addr.812
  %a1.last.addr.813 = getelementptr inbounds i32, ptr %a.bounds.808, i32 1
  store i32 %t811, ptr %a1.last.addr.813
  %fat.data.814 = insertvalue {ptr, ptr} undef, ptr %a.data.809, 0
  %fat.815 = insertvalue {ptr, ptr} %fat.data.814, ptr %a.bounds.808, 1
  %t817 = invoke i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t762, {ptr, ptr} %fat.815, i8 0)
          to label %L288 unwind label %L180
L288:
  %t818 = add i32 0, 0
  %t819 = icmp sgt i32 %t817, %t818
  %t820 = zext i1 %t819 to i8
  %t821 = icmp ne i8 %t820, 0
  br i1 %t821, label %L289, label %L290  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L289:
  ; [sparrow-http-static.adb:173:19]
  ; CALL Remove_Header
  ; apply Remove_Header (procedure)
  %t823 = getelementptr [4 x i8], ptr @.str64, i64 0, i64 0
  %fat.data.824 = insertvalue {ptr, ptr} undef, ptr %t823, 0
  %fat.825 = insertvalue {ptr, ptr} %fat.data.824, ptr @.bnd67, 1
  invoke void @sparrow__http__responses__remove_header_s2600652651(ptr %response_s12508, {ptr, ptr} %fat.825)
          to label %L291 unwind label %L180
L291:
  ; [sparrow-http-static.adb:174:19]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t827 = getelementptr [4 x i8], ptr @.str65, i64 0, i64 0
  %fat.data.828 = insertvalue {ptr, ptr} undef, ptr %t827, 0
  %fat.829 = insertvalue {ptr, ptr} %fat.data.828, ptr @.bnd68, 1
  %t830 = getelementptr [2 x i8], ptr @.str66, i64 0, i64 0
  %fat.data.831 = insertvalue {ptr, ptr} undef, ptr %t830, 0
  %fat.832 = insertvalue {ptr, ptr} %fat.data.831, ptr @.bnd69, 1
  %t833 = load {ptr, ptr}, ptr %tag_s12523
  %a.bounds.834 = extractvalue {ptr, ptr} %fat.832, 1
  %a1.first.addr.835 = getelementptr inbounds i32, ptr %a.bounds.834, i32 0
  %a1.first.836 = load i32, ptr %a1.first.addr.835
  %a1.last.addr.837 = getelementptr inbounds i32, ptr %a.bounds.834, i32 1
  %a1.last.838 = load i32, ptr %a1.last.addr.837
  %a.data.839 = extractvalue {ptr, ptr} %fat.832, 0
  %a.bounds.840 = extractvalue {ptr, ptr} %t833, 1
  %a1.first.addr.841 = getelementptr inbounds i32, ptr %a.bounds.840, i32 0
  %a1.first.842 = load i32, ptr %a1.first.addr.841
  %a1.last.addr.843 = getelementptr inbounds i32, ptr %a.bounds.840, i32 1
  %a1.last.844 = load i32, ptr %a1.last.addr.843
  %a.data.845 = extractvalue {ptr, ptr} %t833, 0
  %t846 = sext i32 %a1.first.836 to i64
  %t847 = sext i32 %a1.last.838 to i64
  %t848 = sub i64 %t847, %t846
  %t849 = add i64 %t848, 1
  %t850 = icmp sgt i64 %t846, %t847
  %t851 = select i1 %t850, i64 0, i64 %t849
  %t852 = sext i32 %a1.first.842 to i64
  %t853 = sext i32 %a1.last.844 to i64
  %t854 = sub i64 %t853, %t852
  %t855 = add i64 %t854, 1
  %t856 = icmp sgt i64 %t852, %t853
  %t857 = select i1 %t856, i64 0, i64 %t855
  %t858 = add i64 %t851, %t857
  %t859 = icmp eq i64 %t851, 0
  %t860 = select i1 %t859, i32 %a1.first.842, i32 %a1.first.836  ; result low (null-left → right's low)
  %t861 = sext i32 %t860 to i64
  %t862 = add i64 %t861, %t858
  %t863 = sub i64 %t862, 1  ; low + total_len - 1
  %t864 = sext i32 %a1.last.844 to i64
  %t865 = select i1 %t859, i64 %t864, i64 %t863  ; result high (null-left → right's high)
  %t866 = icmp ne i64 %t858, 0
  %t868 = sext i32 2147483647 to i64
  %t869 = icmp sgt i64 %t865, %t868
  %t870 = and i1 %t869, %t866  ; upper-bound check (non-null result)
  br i1 %t870, label %L292, label %L293, !prof !0
L292:
  %t871 = ptrtoint ptr @__exc.constraint_error to i64
  %t872 = inttoptr i64 %t871 to ptr
  store ptr %t872, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t873 = load ptr, ptr @__pending_detail
  store ptr %t873, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L293:
  %a.block.bytes.874 = add i64 %t858, 8  ; bounds and elements together
  %a.bounds.875 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.874)
          to label %L294 unwind label %L180
L294:
  %a.data.876 = getelementptr i8, ptr %a.bounds.875, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.876, ptr %a.data.839, i64 %t851, i1 false)
  %t877 = getelementptr i8, ptr %a.data.876, i64 %t851
  call void @llvm.memcpy.p0.p0.i64(ptr %t877, ptr %a.data.845, i64 %t857, i1 false)
  %t878 = trunc i64 %t865 to i32
  %a1.first.addr.879 = getelementptr inbounds i32, ptr %a.bounds.875, i32 0
  store i32 %t860, ptr %a1.first.addr.879
  %a1.last.addr.880 = getelementptr inbounds i32, ptr %a.bounds.875, i32 1
  store i32 %t878, ptr %a1.last.addr.880
  %fat.data.881 = insertvalue {ptr, ptr} undef, ptr %a.data.876, 0
  %fat.882 = insertvalue {ptr, ptr} %fat.data.881, ptr %a.bounds.875, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.829, {ptr, ptr} %fat.882)
          to label %L295 unwind label %L180
L295:
  br label %L284
L290:
  br label %L284
  ; -- END IF
L284:
  ; [sparrow-http-static.adb:176:16]
  ; RETURN from Serve_File
  %ss.mark.held.883 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.883)  ; leaving every secondary stack master
  ret void
L282:
  br label %L256
  ; -- END IF
L256:
  ; [sparrow-http-static.adb:180:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.885 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.885, ptr %ss.mark.884
  ; [sparrow-http-static.adb:181:16]
  ; CONST Asked : {ptr, ptr}
  ; apply Header (function)
  %t887 = getelementptr [5 x i8], ptr @.str67, i64 0, i64 0
  %fat.data.888 = insertvalue {ptr, ptr} undef, ptr %t887, 0
  %fat.889 = insertvalue {ptr, ptr} %fat.data.888, ptr @.bnd70, 1
  %t890 = invoke {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12507, {ptr, ptr} %fat.889)
          to label %L296 unwind label %L180
L296:
  store {ptr, ptr} %t890, ptr %asked_s12529  ; the object IS the result
  ; [sparrow-http-static.adb:182:16]
  ; CONST If_Range : {ptr, ptr}
  ; apply Header (function)
  %t892 = getelementptr [8 x i8], ptr @.str68, i64 0, i64 0
  %fat.data.893 = insertvalue {ptr, ptr} undef, ptr %t892, 0
  %fat.894 = insertvalue {ptr, ptr} %fat.data.893, ptr @.bnd71, 1
  %t895 = invoke {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12507, {ptr, ptr} %fat.894)
          to label %L297 unwind label %L180
L297:
  store {ptr, ptr} %t895, ptr %if_range_s12530  ; the object IS the result
  ; [sparrow-http-static.adb:184:16]
  ; IF statement
  ; -- evaluate condition
  %t897 = load {ptr, ptr}, ptr %asked_s12529
  %a.bounds.898 = extractvalue {ptr, ptr} %t897, 1
  %a1.first.addr.899 = getelementptr inbounds i32, ptr %a.bounds.898, i32 0
  %a1.first.900 = load i32, ptr %a1.first.addr.899
  %a1.last.addr.901 = getelementptr inbounds i32, ptr %a.bounds.898, i32 1
  %a1.last.902 = load i32, ptr %a1.last.addr.901
  %t903 = sext i32 %a1.first.900 to i64
  %t904 = sext i32 %a1.last.902 to i64
  %t905 = sub i64 %t904, %t903
  %t906 = add i64 %t905, 1
  %t907 = icmp sgt i64 %t903, %t904
  %t908 = select i1 %t907, i64 0, i64 %t906
  %t909 = add i32 0, 0
  %t911 = sext i32 %t909 to i64
  %t910 = icmp sgt i64 %t908, %t911
  %t912 = zext i1 %t910 to i8
  %t913 = icmp ne i8 %t912, 0
  br label %Landthen_check301
Landthen_check301:
  br i1 %t913, label %Landthen_right299, label %Landthen_done300
Landthen_right299:
  ; apply Verb (function)
  %t915 = invoke i8 @sparrow__http__requests__verb_s3552537293(ptr %request_s12507)
          to label %L302 unwind label %L180
L302:
  store i1 true, ptr %t916
  %t918 = icmp eq i8 %t915, 0
  %t919 = xor i1 %t918, 1
  %t920 = load i1, ptr %t916
  %t921 = and i1 %t920, %t919
  store i1 %t921, ptr %t916
  %t922 = load i1, ptr %t916
  br i1 %t922, label %L304, label %L303  ; try the next choice while none has matched
L304:
  %t924 = icmp eq i8 %t915, 1
  %t925 = xor i1 %t924, 1
  %t926 = load i1, ptr %t916
  %t927 = and i1 %t926, %t925
  store i1 %t927, ptr %t916
  br label %L303
L303:
  %t928 = load i1, ptr %t916
  %t929 = xor i1 %t928, 1
  %t930 = zext i1 %t929 to i8
  %t931 = icmp ne i8 %t930, 0
  br label %Landthen_merge305
Landthen_merge305:
  br label %Landthen_done300
Landthen_done300:
  %t932 = phi i1 [ false, %Landthen_check301 ], [ %t931, %Landthen_merge305 ]
  %t933 = zext i1 %t932 to i8
  %t934 = icmp ne i8 %t933, 0
  br label %Landthen_check308
Landthen_check308:
  br i1 %t934, label %Landthen_right306, label %Landthen_done307
Landthen_right306:
  %t936 = load {ptr, ptr}, ptr %if_range_s12530
  %a.bounds.937 = extractvalue {ptr, ptr} %t936, 1
  %a1.first.addr.938 = getelementptr inbounds i32, ptr %a.bounds.937, i32 0
  %a1.first.939 = load i32, ptr %a1.first.addr.938
  %a1.last.addr.940 = getelementptr inbounds i32, ptr %a.bounds.937, i32 1
  %a1.last.941 = load i32, ptr %a1.last.addr.940
  %t942 = sext i32 %a1.first.939 to i64
  %t943 = sext i32 %a1.last.941 to i64
  %t944 = sub i64 %t943, %t942
  %t945 = add i64 %t944, 1
  %t946 = icmp sgt i64 %t942, %t943
  %t947 = select i1 %t946, i64 0, i64 %t945
  %t948 = add i32 0, 0
  %t950 = sext i32 %t948 to i64
  %t949 = icmp eq i64 %t947, %t950
  %t951 = zext i1 %t949 to i8
  %t952 = icmp ne i8 %t951, 0
  br label %Lorelse_check311
Lorelse_check311:
  br i1 %t952, label %Lorelse_done310, label %Lorelse_right309
Lorelse_right309:
  %t953 = load {ptr, ptr}, ptr %if_range_s12530
  %t954 = load {ptr, ptr}, ptr %tag_s12523
  %a.bounds.955 = extractvalue {ptr, ptr} %t953, 1
  %a1.first.addr.956 = getelementptr inbounds i32, ptr %a.bounds.955, i32 0
  %a1.first.957 = load i32, ptr %a1.first.addr.956
  %a1.last.addr.958 = getelementptr inbounds i32, ptr %a.bounds.955, i32 1
  %a1.last.959 = load i32, ptr %a1.last.addr.958
  %t960 = sext i32 %a1.first.957 to i64
  %t961 = sext i32 %a1.last.959 to i64
  %t962 = sub i64 %t961, %t960
  %t963 = add i64 %t962, 1
  %t964 = icmp sgt i64 %t960, %t961
  %t965 = select i1 %t964, i64 0, i64 %t963
  %a.bounds.966 = extractvalue {ptr, ptr} %t954, 1
  %a1.first.addr.967 = getelementptr inbounds i32, ptr %a.bounds.966, i32 0
  %a1.first.968 = load i32, ptr %a1.first.addr.967
  %a1.last.addr.969 = getelementptr inbounds i32, ptr %a.bounds.966, i32 1
  %a1.last.970 = load i32, ptr %a1.last.addr.969
  %t971 = sext i32 %a1.first.968 to i64
  %t972 = sext i32 %a1.last.970 to i64
  %t973 = sub i64 %t972, %t971
  %t974 = add i64 %t973, 1
  %t975 = icmp sgt i64 %t971, %t972
  %t976 = select i1 %t975, i64 0, i64 %t974
  %t977 = icmp eq i64 %t965, %t976
  %a.data.978 = extractvalue {ptr, ptr} %t953, 0
  %a.data.979 = extractvalue {ptr, ptr} %t954, 0
  %t980 = icmp eq i64 %t965, 0
  %t981 = icmp eq i64 %t976, 0
  %t982 = and i1 %t980, %t981
  store i1 %t977, ptr %t983
  br i1 %t977, label %L312, label %L313
L312:
  %t984 = invoke i32 @memcmp (ptr %a.data.978, ptr %a.data.979, i64 %t965)
          to label %L314 unwind label %L180
L314:
  %t985 = icmp eq i32 %t984, 0
  store i1 %t985, ptr %t983
  br label %L313
L313:
  %t986 = load i1, ptr %t983
  %t987 = or i1 %t982, %t986
  %t988 = zext i1 %t987 to i8
  %t989 = icmp ne i8 %t988, 0
  br label %Lorelse_merge315
Lorelse_merge315:
  br label %Lorelse_done310
Lorelse_done310:
  %t990 = phi i1 [ true, %Lorelse_check311 ], [ %t989, %Lorelse_merge315 ]
  %t991 = zext i1 %t990 to i8
  %t992 = icmp ne i8 %t991, 0
  br label %Lorelse_check318
Lorelse_check318:
  br i1 %t992, label %Lorelse_done317, label %Lorelse_right316
Lorelse_right316:
  %t993 = load {ptr, ptr}, ptr %if_range_s12530
  %t994 = load {ptr, ptr}, ptr %date_s12524
  %a.bounds.995 = extractvalue {ptr, ptr} %t993, 1
  %a1.first.addr.996 = getelementptr inbounds i32, ptr %a.bounds.995, i32 0
  %a1.first.997 = load i32, ptr %a1.first.addr.996
  %a1.last.addr.998 = getelementptr inbounds i32, ptr %a.bounds.995, i32 1
  %a1.last.999 = load i32, ptr %a1.last.addr.998
  %t1000 = sext i32 %a1.first.997 to i64
  %t1001 = sext i32 %a1.last.999 to i64
  %t1002 = sub i64 %t1001, %t1000
  %t1003 = add i64 %t1002, 1
  %t1004 = icmp sgt i64 %t1000, %t1001
  %t1005 = select i1 %t1004, i64 0, i64 %t1003
  %a.bounds.1006 = extractvalue {ptr, ptr} %t994, 1
  %a1.first.addr.1007 = getelementptr inbounds i32, ptr %a.bounds.1006, i32 0
  %a1.first.1008 = load i32, ptr %a1.first.addr.1007
  %a1.last.addr.1009 = getelementptr inbounds i32, ptr %a.bounds.1006, i32 1
  %a1.last.1010 = load i32, ptr %a1.last.addr.1009
  %t1011 = sext i32 %a1.first.1008 to i64
  %t1012 = sext i32 %a1.last.1010 to i64
  %t1013 = sub i64 %t1012, %t1011
  %t1014 = add i64 %t1013, 1
  %t1015 = icmp sgt i64 %t1011, %t1012
  %t1016 = select i1 %t1015, i64 0, i64 %t1014
  %t1017 = icmp eq i64 %t1005, %t1016
  %a.data.1018 = extractvalue {ptr, ptr} %t993, 0
  %a.data.1019 = extractvalue {ptr, ptr} %t994, 0
  %t1020 = icmp eq i64 %t1005, 0
  %t1021 = icmp eq i64 %t1016, 0
  %t1022 = and i1 %t1020, %t1021
  store i1 %t1017, ptr %t1023
  br i1 %t1017, label %L319, label %L320
L319:
  %t1024 = invoke i32 @memcmp (ptr %a.data.1018, ptr %a.data.1019, i64 %t1005)
          to label %L321 unwind label %L180
L321:
  %t1025 = icmp eq i32 %t1024, 0
  store i1 %t1025, ptr %t1023
  br label %L320
L320:
  %t1026 = load i1, ptr %t1023
  %t1027 = or i1 %t1022, %t1026
  %t1028 = zext i1 %t1027 to i8
  %t1029 = icmp ne i8 %t1028, 0
  br label %Lorelse_merge322
Lorelse_merge322:
  br label %Lorelse_done317
Lorelse_done317:
  %t1030 = phi i1 [ true, %Lorelse_check318 ], [ %t1029, %Lorelse_merge322 ]
  %t1031 = zext i1 %t1030 to i8
  %t1032 = icmp ne i8 %t1031, 0
  br label %Landthen_merge323
Landthen_merge323:
  br label %Landthen_done307
Landthen_done307:
  %t1033 = phi i1 [ false, %Landthen_check308 ], [ %t1032, %Landthen_merge323 ]
  %t1034 = zext i1 %t1033 to i8
  %t1035 = icmp ne i8 %t1034, 0
  br i1 %t1035, label %L324, label %L325  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L324:
  ; [sparrow-http-static.adb:187:19]
  ; ASSIGN Wanted :=
  ; apply Parse (function)
  %t1037 = load {ptr, ptr}, ptr %asked_s12529
  ; apply Byte_Count (type conversion)
  %t1039 = load i64, ptr %length_s12521
  %t1040 = add i32 0, 2
  %t1041 = add i32 0, 62
  %t1043 = sext i32 %t1040 to i64
  %t1044 = sext i32 %t1041 to i64
  %t1045 = icmp slt i64 %t1044, 0
  br i1 %t1045, label %L327, label %L326, !prof !0
L327:
  %t1046 = ptrtoint ptr @__exc.constraint_error to i64
  %t1047 = inttoptr i64 %t1046 to ptr
  store ptr %t1047, ptr @__current_exception  ; negative exponent
  %t1048 = load ptr, ptr @__pending_detail
  store ptr %t1048, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L326:
  %t1049 = icmp sgt i64 %t1044, 62
  br i1 %t1049, label %L328, label %L329, !prof !0
L328:
  %t1050 = ptrtoint ptr @__exc.constraint_error to i64
  %t1051 = inttoptr i64 %t1050 to ptr
  store ptr %t1051, ptr @__current_exception  ; exponentiation overflow
  %t1052 = load ptr, ptr @__pending_detail
  store ptr %t1052, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L329:
  %t1053 = icmp ult i64 %t1044, 64
  %t1054 = shl i64 1, %t1044  ; 2 ** N
  %t1055 = select i1 %t1053, i64 %t1054, i64 0
  %t1056 = icmp slt i64 %t1039, %t1055
  %t1038 = select i1 %t1056, i64 %t1039, i64 %t1055  ; 'MIN
  %t1059 = sext i32 0 to i64
  %t1060 = icmp sge i64 %t1038, %t1059
  %t1061 = icmp sle i64 %t1038, 4611686018427387904
  %t1062 = and i1 %t1060, %t1061
  br i1 %t1062, label %L331, label %L330, !prof !1
L330:
  %t1063 = ptrtoint ptr @__exc.constraint_error to i64
  %t1064 = inttoptr i64 %t1063 to ptr
  store ptr %t1064, ptr @__current_exception  ; bound check
  %t1065 = load ptr, ptr @__pending_detail
  store ptr %t1065, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L331:
  %t1066 = invoke i136 @sparrow__http__ranges__parse_s2438834151({ptr, ptr} %t1037, i64 %t1038)
          to label %L332 unwind label %L180
L332:
  store i136 %t1066, ptr %t1067, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %wanted_s12528, ptr %t1067, i64 17, i1 false)
  br label %L298
L325:
  br label %L298
  ; -- END IF
L298:
  %ss.mark.held.1069 = load { ptr, i64, i64 }, ptr %ss.mark.884
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1069)  ; secondary stack master left
  ; [sparrow-http-static.adb:191:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t1071 = getelementptr i8, ptr %wanted_s12528, i64 0  ; field
  %t1072 = load i8, ptr %t1071  ; .Kind
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t1072, label %L333 [ i8 2, label %L334 i8 1, label %L335 i8 0, label %L336 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L334)
L334:
  ; [sparrow-http-static.adb:193:19]
  ; CALL Fail
  ; apply Fail (procedure)
  invoke void @sparrow__http__responses__fail_s3285478788(ptr %response_s12508, i16 416)
          to label %L337 unwind label %L180
L337:
  ; [sparrow-http-static.adb:194:19]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t1076 = getelementptr [13 x i8], ptr @.str69, i64 0, i64 0
  %fat.data.1077 = insertvalue {ptr, ptr} undef, ptr %t1076, 0
  %fat.1078 = insertvalue {ptr, ptr} %fat.data.1077, ptr @.bnd72, 1
  %t1079 = getelementptr [8 x i8], ptr @.str70, i64 0, i64 0
  %fat.data.1080 = insertvalue {ptr, ptr} undef, ptr %t1079, 0
  %fat.1081 = insertvalue {ptr, ptr} %fat.data.1080, ptr @.bnd73, 1
  ; apply Image (function)
  %t1082 = load i64, ptr %length_s12521
  %t1083 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t1082)
          to label %L338 unwind label %L180
L338:
  %a.bounds.1084 = extractvalue {ptr, ptr} %fat.1081, 1
  %a1.first.addr.1085 = getelementptr inbounds i32, ptr %a.bounds.1084, i32 0
  %a1.first.1086 = load i32, ptr %a1.first.addr.1085
  %a1.last.addr.1087 = getelementptr inbounds i32, ptr %a.bounds.1084, i32 1
  %a1.last.1088 = load i32, ptr %a1.last.addr.1087
  %a.data.1089 = extractvalue {ptr, ptr} %fat.1081, 0
  %a.bounds.1090 = extractvalue {ptr, ptr} %t1083, 1
  %a1.first.addr.1091 = getelementptr inbounds i32, ptr %a.bounds.1090, i32 0
  %a1.first.1092 = load i32, ptr %a1.first.addr.1091
  %a1.last.addr.1093 = getelementptr inbounds i32, ptr %a.bounds.1090, i32 1
  %a1.last.1094 = load i32, ptr %a1.last.addr.1093
  %a.data.1095 = extractvalue {ptr, ptr} %t1083, 0
  %t1096 = sext i32 %a1.first.1086 to i64
  %t1097 = sext i32 %a1.last.1088 to i64
  %t1098 = sub i64 %t1097, %t1096
  %t1099 = add i64 %t1098, 1
  %t1100 = icmp sgt i64 %t1096, %t1097
  %t1101 = select i1 %t1100, i64 0, i64 %t1099
  %t1102 = sext i32 %a1.first.1092 to i64
  %t1103 = sext i32 %a1.last.1094 to i64
  %t1104 = sub i64 %t1103, %t1102
  %t1105 = add i64 %t1104, 1
  %t1106 = icmp sgt i64 %t1102, %t1103
  %t1107 = select i1 %t1106, i64 0, i64 %t1105
  %t1108 = add i64 %t1101, %t1107
  %t1109 = icmp eq i64 %t1101, 0
  %t1110 = select i1 %t1109, i32 %a1.first.1092, i32 %a1.first.1086  ; result low (null-left → right's low)
  %t1111 = sext i32 %t1110 to i64
  %t1112 = add i64 %t1111, %t1108
  %t1113 = sub i64 %t1112, 1  ; low + total_len - 1
  %t1114 = sext i32 %a1.last.1094 to i64
  %t1115 = select i1 %t1109, i64 %t1114, i64 %t1113  ; result high (null-left → right's high)
  %t1116 = icmp ne i64 %t1108, 0
  %t1118 = sext i32 2147483647 to i64
  %t1119 = icmp sgt i64 %t1115, %t1118
  %t1120 = and i1 %t1119, %t1116  ; upper-bound check (non-null result)
  br i1 %t1120, label %L339, label %L340, !prof !0
L339:
  %t1121 = ptrtoint ptr @__exc.constraint_error to i64
  %t1122 = inttoptr i64 %t1121 to ptr
  store ptr %t1122, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t1123 = load ptr, ptr @__pending_detail
  store ptr %t1123, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L340:
  %a.block.bytes.1124 = add i64 %t1108, 8  ; bounds and elements together
  %a.bounds.1125 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1124)
          to label %L341 unwind label %L180
L341:
  %a.data.1126 = getelementptr i8, ptr %a.bounds.1125, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1126, ptr %a.data.1089, i64 %t1101, i1 false)
  %t1127 = getelementptr i8, ptr %a.data.1126, i64 %t1101
  call void @llvm.memcpy.p0.p0.i64(ptr %t1127, ptr %a.data.1095, i64 %t1107, i1 false)
  %t1128 = trunc i64 %t1115 to i32
  %a1.first.addr.1129 = getelementptr inbounds i32, ptr %a.bounds.1125, i32 0
  store i32 %t1110, ptr %a1.first.addr.1129
  %a1.last.addr.1130 = getelementptr inbounds i32, ptr %a.bounds.1125, i32 1
  store i32 %t1128, ptr %a1.last.addr.1130
  %fat.data.1131 = insertvalue {ptr, ptr} undef, ptr %a.data.1126, 0
  %fat.1132 = insertvalue {ptr, ptr} %fat.data.1131, ptr %a.bounds.1125, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.1078, {ptr, ptr} %fat.1132)
          to label %L342 unwind label %L180
L342:
  br label %L333
  ; -- alternative #2 body (L335)
L335:
  ; [sparrow-http-static.adb:198:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.1134 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1134, ptr %ss.mark.1133
  ; [sparrow-http-static.adb:199:22]
  ; CONST Last : i64
  %t1137 = getelementptr i8, ptr %wanted_s12528, i64 9  ; field
  %t1138 = load i64, ptr %t1137  ; .Last
  %t1140 = getelementptr i8, ptr %wanted_s12528, i64 1  ; field
  %t1141 = load i64, ptr %t1140  ; .First
  %t1144 = sext i32 67108864 to i64
  %t1145 = add nsw i64 %t1141, %t1144  ; wrapping here is erroneous or impossible
  %t1146 = add i32 0, 1
  %t1148 = sext i32 %t1146 to i64
  %t1149 = sub nsw i64 %t1145, %t1148  ; wrapping here is erroneous or impossible
  %t1150 = icmp slt i64 %t1138, %t1149
  %t1135 = select i1 %t1150, i64 %t1138, i64 %t1149  ; 'MIN
  store i64 %t1135, ptr %last_s12531
  ; [sparrow-http-static.adb:202:22]
  ; ASSIGN .Status :=
  %t1152 = getelementptr i8, ptr %response_s12508, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 206, ptr %t1152  ; assignment
  ; [sparrow-http-static.adb:203:22]
  ; CALL Set_Content_Type
  ; apply Set_Content_Type (procedure)
  %t1155 = load {ptr, ptr}, ptr %media_type_s12526
  invoke void @sparrow__http__responses__set_content_type_s2600652651(ptr %response_s12508, {ptr, ptr} %t1155)
          to label %L343 unwind label %L180
L343:
  ; [sparrow-http-static.adb:204:22]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t1157 = getelementptr [13 x i8], ptr @.str71, i64 0, i64 0
  %fat.data.1158 = insertvalue {ptr, ptr} undef, ptr %t1157, 0
  %fat.1159 = insertvalue {ptr, ptr} %fat.data.1158, ptr @.bnd74, 1
  %t1160 = getelementptr [6 x i8], ptr @.str72, i64 0, i64 0
  %fat.data.1161 = insertvalue {ptr, ptr} undef, ptr %t1160, 0
  %fat.1162 = insertvalue {ptr, ptr} %fat.data.1161, ptr @.bnd75, 1
  ; apply Image (function)
  %t1164 = getelementptr i8, ptr %wanted_s12528, i64 1  ; field
  %t1165 = load i64, ptr %t1164  ; .First
  %t1166 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t1165)
          to label %L344 unwind label %L180
L344:
  %t1167 = getelementptr [1 x i8], ptr @.str73, i64 0, i64 0
  %fat.data.1168 = insertvalue {ptr, ptr} undef, ptr %t1167, 0
  %fat.1169 = insertvalue {ptr, ptr} %fat.data.1168, ptr @.bnd76, 1
  ; apply Image (function)
  %t1170 = load i64, ptr %last_s12531
  %t1171 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t1170)
          to label %L345 unwind label %L180
L345:
  %t1172 = getelementptr [1 x i8], ptr @.str74, i64 0, i64 0
  %fat.data.1173 = insertvalue {ptr, ptr} undef, ptr %t1172, 0
  %fat.1174 = insertvalue {ptr, ptr} %fat.data.1173, ptr @.bnd77, 1
  ; apply Image (function)
  %t1175 = load i64, ptr %length_s12521
  %t1176 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t1175)
          to label %L346 unwind label %L180
L346:
  %a.bounds.1177 = extractvalue {ptr, ptr} %fat.1162, 1
  %a1.first.addr.1178 = getelementptr inbounds i32, ptr %a.bounds.1177, i32 0
  %a1.first.1179 = load i32, ptr %a1.first.addr.1178
  %a1.last.addr.1180 = getelementptr inbounds i32, ptr %a.bounds.1177, i32 1
  %a1.last.1181 = load i32, ptr %a1.last.addr.1180
  %a.data.1182 = extractvalue {ptr, ptr} %fat.1162, 0
  %a.bounds.1183 = extractvalue {ptr, ptr} %t1166, 1
  %a1.first.addr.1184 = getelementptr inbounds i32, ptr %a.bounds.1183, i32 0
  %a1.first.1185 = load i32, ptr %a1.first.addr.1184
  %a1.last.addr.1186 = getelementptr inbounds i32, ptr %a.bounds.1183, i32 1
  %a1.last.1187 = load i32, ptr %a1.last.addr.1186
  %a.data.1188 = extractvalue {ptr, ptr} %t1166, 0
  %a.bounds.1189 = extractvalue {ptr, ptr} %fat.1169, 1
  %a1.first.addr.1190 = getelementptr inbounds i32, ptr %a.bounds.1189, i32 0
  %a1.first.1191 = load i32, ptr %a1.first.addr.1190
  %a1.last.addr.1192 = getelementptr inbounds i32, ptr %a.bounds.1189, i32 1
  %a1.last.1193 = load i32, ptr %a1.last.addr.1192
  %a.data.1194 = extractvalue {ptr, ptr} %fat.1169, 0
  %a.bounds.1195 = extractvalue {ptr, ptr} %t1171, 1
  %a1.first.addr.1196 = getelementptr inbounds i32, ptr %a.bounds.1195, i32 0
  %a1.first.1197 = load i32, ptr %a1.first.addr.1196
  %a1.last.addr.1198 = getelementptr inbounds i32, ptr %a.bounds.1195, i32 1
  %a1.last.1199 = load i32, ptr %a1.last.addr.1198
  %a.data.1200 = extractvalue {ptr, ptr} %t1171, 0
  %a.bounds.1201 = extractvalue {ptr, ptr} %fat.1174, 1
  %a1.first.addr.1202 = getelementptr inbounds i32, ptr %a.bounds.1201, i32 0
  %a1.first.1203 = load i32, ptr %a1.first.addr.1202
  %a1.last.addr.1204 = getelementptr inbounds i32, ptr %a.bounds.1201, i32 1
  %a1.last.1205 = load i32, ptr %a1.last.addr.1204
  %a.data.1206 = extractvalue {ptr, ptr} %fat.1174, 0
  %a.bounds.1207 = extractvalue {ptr, ptr} %t1176, 1
  %a1.first.addr.1208 = getelementptr inbounds i32, ptr %a.bounds.1207, i32 0
  %a1.first.1209 = load i32, ptr %a1.first.addr.1208
  %a1.last.addr.1210 = getelementptr inbounds i32, ptr %a.bounds.1207, i32 1
  %a1.last.1211 = load i32, ptr %a1.last.addr.1210
  %a.data.1212 = extractvalue {ptr, ptr} %t1176, 0
  %t1213 = sext i32 %a1.first.1179 to i64
  %t1214 = sext i32 %a1.last.1181 to i64
  %t1215 = sub i64 %t1214, %t1213
  %t1216 = add i64 %t1215, 1
  %t1217 = icmp sgt i64 %t1213, %t1214
  %t1218 = select i1 %t1217, i64 0, i64 %t1216
  %t1219 = sext i32 %a1.first.1185 to i64
  %t1220 = sext i32 %a1.last.1187 to i64
  %t1221 = sub i64 %t1220, %t1219
  %t1222 = add i64 %t1221, 1
  %t1223 = icmp sgt i64 %t1219, %t1220
  %t1224 = select i1 %t1223, i64 0, i64 %t1222
  %t1225 = add i64 %t1218, %t1224
  %t1226 = sext i32 %a1.first.1191 to i64
  %t1227 = sext i32 %a1.last.1193 to i64
  %t1228 = sub i64 %t1227, %t1226
  %t1229 = add i64 %t1228, 1
  %t1230 = icmp sgt i64 %t1226, %t1227
  %t1231 = select i1 %t1230, i64 0, i64 %t1229
  %t1232 = add i64 %t1225, %t1231
  %t1233 = sext i32 %a1.first.1197 to i64
  %t1234 = sext i32 %a1.last.1199 to i64
  %t1235 = sub i64 %t1234, %t1233
  %t1236 = add i64 %t1235, 1
  %t1237 = icmp sgt i64 %t1233, %t1234
  %t1238 = select i1 %t1237, i64 0, i64 %t1236
  %t1239 = add i64 %t1232, %t1238
  %t1240 = sext i32 %a1.first.1203 to i64
  %t1241 = sext i32 %a1.last.1205 to i64
  %t1242 = sub i64 %t1241, %t1240
  %t1243 = add i64 %t1242, 1
  %t1244 = icmp sgt i64 %t1240, %t1241
  %t1245 = select i1 %t1244, i64 0, i64 %t1243
  %t1246 = add i64 %t1239, %t1245
  %t1247 = sext i32 %a1.first.1209 to i64
  %t1248 = sext i32 %a1.last.1211 to i64
  %t1249 = sub i64 %t1248, %t1247
  %t1250 = add i64 %t1249, 1
  %t1251 = icmp sgt i64 %t1247, %t1248
  %t1252 = select i1 %t1251, i64 0, i64 %t1250
  %t1253 = add i64 %t1246, %t1252
  %t1254 = icmp eq i64 %t1218, 0
  %t1255 = select i1 %t1254, i32 %a1.first.1185, i32 %a1.first.1179  ; result low (null-left → right's low)
  %t1256 = icmp eq i64 %t1225, 0
  %t1257 = select i1 %t1256, i32 %a1.first.1191, i32 %t1255  ; result low (null-left → right's low)
  %t1258 = icmp eq i64 %t1232, 0
  %t1259 = select i1 %t1258, i32 %a1.first.1197, i32 %t1257  ; result low (null-left → right's low)
  %t1260 = icmp eq i64 %t1239, 0
  %t1261 = select i1 %t1260, i32 %a1.first.1203, i32 %t1259  ; result low (null-left → right's low)
  %t1262 = icmp eq i64 %t1246, 0
  %t1263 = select i1 %t1262, i32 %a1.first.1209, i32 %t1261  ; result low (null-left → right's low)
  %t1264 = sext i32 %t1263 to i64
  %t1265 = add i64 %t1264, %t1253
  %t1266 = sub i64 %t1265, 1  ; low + total_len - 1
  %t1267 = sext i32 %a1.last.1211 to i64
  %t1268 = select i1 %t1262, i64 %t1267, i64 %t1266  ; result high (null-left → right's high)
  %t1269 = icmp ne i64 %t1253, 0
  %t1271 = sext i32 2147483647 to i64
  %t1272 = icmp sgt i64 %t1268, %t1271
  %t1273 = and i1 %t1272, %t1269  ; upper-bound check (non-null result)
  br i1 %t1273, label %L347, label %L348, !prof !0
L347:
  %t1274 = ptrtoint ptr @__exc.constraint_error to i64
  %t1275 = inttoptr i64 %t1274 to ptr
  store ptr %t1275, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t1276 = load ptr, ptr @__pending_detail
  store ptr %t1276, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L348:
  %a.block.bytes.1277 = add i64 %t1253, 8  ; bounds and elements together
  %a.bounds.1278 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1277)
          to label %L349 unwind label %L180
L349:
  %a.data.1279 = getelementptr i8, ptr %a.bounds.1278, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1279, ptr %a.data.1182, i64 %t1218, i1 false)
  %t1280 = getelementptr i8, ptr %a.data.1279, i64 %t1218
  call void @llvm.memcpy.p0.p0.i64(ptr %t1280, ptr %a.data.1188, i64 %t1224, i1 false)
  %t1281 = add i64 %t1218, %t1224  ; past operand 2
  %t1282 = getelementptr i8, ptr %a.data.1279, i64 %t1281
  call void @llvm.memcpy.p0.p0.i64(ptr %t1282, ptr %a.data.1194, i64 %t1231, i1 false)
  %t1283 = add i64 %t1281, %t1231  ; past operand 3
  %t1284 = getelementptr i8, ptr %a.data.1279, i64 %t1283
  call void @llvm.memcpy.p0.p0.i64(ptr %t1284, ptr %a.data.1200, i64 %t1238, i1 false)
  %t1285 = add i64 %t1283, %t1238  ; past operand 4
  %t1286 = getelementptr i8, ptr %a.data.1279, i64 %t1285
  call void @llvm.memcpy.p0.p0.i64(ptr %t1286, ptr %a.data.1206, i64 %t1245, i1 false)
  %t1287 = add i64 %t1285, %t1245  ; past operand 5
  %t1288 = getelementptr i8, ptr %a.data.1279, i64 %t1287
  call void @llvm.memcpy.p0.p0.i64(ptr %t1288, ptr %a.data.1212, i64 %t1252, i1 false)
  %t1289 = trunc i64 %t1268 to i32
  %a1.first.addr.1290 = getelementptr inbounds i32, ptr %a.bounds.1278, i32 0
  store i32 %t1263, ptr %a1.first.addr.1290
  %a1.last.addr.1291 = getelementptr inbounds i32, ptr %a.bounds.1278, i32 1
  store i32 %t1289, ptr %a1.last.addr.1291
  %fat.data.1292 = insertvalue {ptr, ptr} undef, ptr %a.data.1279, 0
  %fat.1293 = insertvalue {ptr, ptr} %fat.data.1292, ptr %a.bounds.1278, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.1159, {ptr, ptr} %fat.1293)
          to label %L350 unwind label %L180
L350:
  ; [sparrow-http-static.adb:207:22]
  ; CALL Read
  ; apply Read (procedure)
  %t1294 = load {ptr, ptr}, ptr %full_s12520
  %t1296 = getelementptr i8, ptr %wanted_s12528, i64 1  ; field
  %t1297 = load i64, ptr %t1296  ; .First
  ; apply NATURAL (type conversion)
  %t1298 = load i64, ptr %last_s12531
  %t1300 = getelementptr i8, ptr %wanted_s12528, i64 1  ; field
  %t1301 = load i64, ptr %t1300  ; .First
  %t1303 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t1298, i64 %t1301)
  %t1304 = extractvalue {i64, i1} %t1303, 0
  %t1305 = extractvalue {i64, i1} %t1303, 1
  br i1 %t1305, label %L351, label %L352, !prof !0
L351:
  %t1306 = ptrtoint ptr @__exc.constraint_error to i64
  %t1307 = inttoptr i64 %t1306 to ptr
  store ptr %t1307, ptr @__current_exception  ; arithmetic overflow
  %t1308 = load ptr, ptr @__pending_detail
  store ptr %t1308, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L352:
  %t1309 = add i32 0, 1
  %t1311 = sext i32 %t1309 to i64
  %t1312 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t1304, i64 %t1311)
  %t1313 = extractvalue {i64, i1} %t1312, 0
  %t1314 = extractvalue {i64, i1} %t1312, 1
  br i1 %t1314, label %L353, label %L354, !prof !0
L353:
  %t1315 = ptrtoint ptr @__exc.constraint_error to i64
  %t1316 = inttoptr i64 %t1315 to ptr
  store ptr %t1316, ptr @__current_exception  ; arithmetic overflow
  %t1317 = load ptr, ptr @__pending_detail
  store ptr %t1317, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L354:
  %t1320 = sext i32 0 to i64
  %t1321 = sext i32 2147483647 to i64
  %t1322 = icmp sge i64 %t1313, %t1320
  %t1323 = icmp sle i64 %t1313, %t1321
  %t1324 = and i1 %t1322, %t1323
  br i1 %t1324, label %L356, label %L355, !prof !1
L355:
  %t1325 = ptrtoint ptr @__exc.constraint_error to i64
  %t1326 = inttoptr i64 %t1325 to ptr
  store ptr %t1326, ptr @__current_exception  ; bound check
  %t1327 = load ptr, ptr @__pending_detail
  store ptr %t1327, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L356:
  %t1328 = trunc i64 %t1313 to i32
  invoke void @read_s12514(ptr %__frame_base, {ptr, ptr} %t1294, i64 %t1297, i32 %t1328)
          to label %L357 unwind label %L180
L357:
  %ss.mark.held.1329 = load { ptr, i64, i64 }, ptr %ss.mark.1133
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1329)  ; secondary stack master left
  br label %L333
  ; -- alternative #3 body (L336)
L336:
  ; [sparrow-http-static.adb:212:19]
  ; IF statement
  ; -- evaluate condition
  %t1330 = load i8, ptr %shrinks_s12527, !range !7
  %t1331 = icmp ne i8 %t1330, 0
  br label %Landthen_check361
Landthen_check361:
  br i1 %t1331, label %Landthen_right359, label %Landthen_done360
Landthen_right359:
  ; apply Accepts_Gzip (function)
  ; apply Header (function)
  %t1333 = getelementptr [15 x i8], ptr @.str75, i64 0, i64 0
  %fat.data.1334 = insertvalue {ptr, ptr} undef, ptr %t1333, 0
  %fat.1335 = insertvalue {ptr, ptr} %fat.data.1334, ptr @.bnd78, 1
  %t1336 = invoke {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12507, {ptr, ptr} %fat.1335)
          to label %L362 unwind label %L180
L362:
  %t1337 = invoke i8 @sparrow__http__compression__accepts_gzip_s3862502820({ptr, ptr} %t1336)
          to label %L363 unwind label %L180
L363:
  %t1338 = icmp ne i8 %t1337, 0
  br label %Landthen_merge364
Landthen_merge364:
  br label %Landthen_done360
Landthen_done360:
  %t1339 = phi i1 [ false, %Landthen_check361 ], [ %t1338, %Landthen_merge364 ]
  %t1340 = zext i1 %t1339 to i8
  %t1341 = icmp ne i8 %t1340, 0
  br label %Landthen_check367
Landthen_check367:
  br i1 %t1341, label %Landthen_right365, label %Landthen_done366
Landthen_right365:
  ; apply Is_File (function)
  %t1342 = load {ptr, ptr}, ptr %full_s12520
  %t1343 = getelementptr [3 x i8], ptr @.str76, i64 0, i64 0
  %fat.data.1344 = insertvalue {ptr, ptr} undef, ptr %t1343, 0
  %fat.1345 = insertvalue {ptr, ptr} %fat.data.1344, ptr @.bnd79, 1
  %a.bounds.1346 = extractvalue {ptr, ptr} %t1342, 1
  %a1.first.addr.1347 = getelementptr inbounds i32, ptr %a.bounds.1346, i32 0
  %a1.first.1348 = load i32, ptr %a1.first.addr.1347
  %a1.last.addr.1349 = getelementptr inbounds i32, ptr %a.bounds.1346, i32 1
  %a1.last.1350 = load i32, ptr %a1.last.addr.1349
  %a.data.1351 = extractvalue {ptr, ptr} %t1342, 0
  %a.bounds.1352 = extractvalue {ptr, ptr} %fat.1345, 1
  %a1.first.addr.1353 = getelementptr inbounds i32, ptr %a.bounds.1352, i32 0
  %a1.first.1354 = load i32, ptr %a1.first.addr.1353
  %a1.last.addr.1355 = getelementptr inbounds i32, ptr %a.bounds.1352, i32 1
  %a1.last.1356 = load i32, ptr %a1.last.addr.1355
  %a.data.1357 = extractvalue {ptr, ptr} %fat.1345, 0
  %t1358 = sext i32 %a1.first.1348 to i64
  %t1359 = sext i32 %a1.last.1350 to i64
  %t1360 = sub i64 %t1359, %t1358
  %t1361 = add i64 %t1360, 1
  %t1362 = icmp sgt i64 %t1358, %t1359
  %t1363 = select i1 %t1362, i64 0, i64 %t1361
  %t1364 = sext i32 %a1.first.1354 to i64
  %t1365 = sext i32 %a1.last.1356 to i64
  %t1366 = sub i64 %t1365, %t1364
  %t1367 = add i64 %t1366, 1
  %t1368 = icmp sgt i64 %t1364, %t1365
  %t1369 = select i1 %t1368, i64 0, i64 %t1367
  %t1370 = add i64 %t1363, %t1369
  %t1371 = icmp eq i64 %t1363, 0
  %t1372 = select i1 %t1371, i32 %a1.first.1354, i32 %a1.first.1348  ; result low (null-left → right's low)
  %t1373 = sext i32 %t1372 to i64
  %t1374 = add i64 %t1373, %t1370
  %t1375 = sub i64 %t1374, 1  ; low + total_len - 1
  %t1376 = sext i32 %a1.last.1356 to i64
  %t1377 = select i1 %t1371, i64 %t1376, i64 %t1375  ; result high (null-left → right's high)
  %t1378 = icmp ne i64 %t1370, 0
  %t1380 = sext i32 2147483647 to i64
  %t1381 = icmp sgt i64 %t1377, %t1380
  %t1382 = and i1 %t1381, %t1378  ; upper-bound check (non-null result)
  br i1 %t1382, label %L368, label %L369, !prof !0
L368:
  %t1383 = ptrtoint ptr @__exc.constraint_error to i64
  %t1384 = inttoptr i64 %t1383 to ptr
  store ptr %t1384, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t1385 = load ptr, ptr @__pending_detail
  store ptr %t1385, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L369:
  %a.block.bytes.1386 = add i64 %t1370, 8  ; bounds and elements together
  %a.bounds.1387 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1386)
          to label %L370 unwind label %L180
L370:
  %a.data.1388 = getelementptr i8, ptr %a.bounds.1387, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1388, ptr %a.data.1351, i64 %t1363, i1 false)
  %t1389 = getelementptr i8, ptr %a.data.1388, i64 %t1363
  call void @llvm.memcpy.p0.p0.i64(ptr %t1389, ptr %a.data.1357, i64 %t1369, i1 false)
  %t1390 = trunc i64 %t1377 to i32
  %a1.first.addr.1391 = getelementptr inbounds i32, ptr %a.bounds.1387, i32 0
  store i32 %t1372, ptr %a1.first.addr.1391
  %a1.last.addr.1392 = getelementptr inbounds i32, ptr %a.bounds.1387, i32 1
  store i32 %t1390, ptr %a1.last.addr.1392
  %fat.data.1393 = insertvalue {ptr, ptr} undef, ptr %a.data.1388, 0
  %fat.1394 = insertvalue {ptr, ptr} %fat.data.1393, ptr %a.bounds.1387, 1
  %t1395 = invoke i8 @sparrow__os__is_file_s3862502820({ptr, ptr} %fat.1394)
          to label %L371 unwind label %L180
L371:
  %t1396 = icmp ne i8 %t1395, 0
  br label %Landthen_merge372
Landthen_merge372:
  br label %Landthen_done366
Landthen_done366:
  %t1397 = phi i1 [ false, %Landthen_check367 ], [ %t1396, %Landthen_merge372 ]
  %t1398 = zext i1 %t1397 to i8
  %t1399 = icmp ne i8 %t1398, 0
  br label %Landthen_check375
Landthen_check375:
  br i1 %t1399, label %Landthen_right373, label %Landthen_done374
Landthen_right373:
  ; apply Size (function)
  %t1400 = load {ptr, ptr}, ptr %full_s12520
  %t1401 = getelementptr [3 x i8], ptr @.str77, i64 0, i64 0
  %fat.data.1402 = insertvalue {ptr, ptr} undef, ptr %t1401, 0
  %fat.1403 = insertvalue {ptr, ptr} %fat.data.1402, ptr @.bnd80, 1
  %a.bounds.1404 = extractvalue {ptr, ptr} %t1400, 1
  %a1.first.addr.1405 = getelementptr inbounds i32, ptr %a.bounds.1404, i32 0
  %a1.first.1406 = load i32, ptr %a1.first.addr.1405
  %a1.last.addr.1407 = getelementptr inbounds i32, ptr %a.bounds.1404, i32 1
  %a1.last.1408 = load i32, ptr %a1.last.addr.1407
  %a.data.1409 = extractvalue {ptr, ptr} %t1400, 0
  %a.bounds.1410 = extractvalue {ptr, ptr} %fat.1403, 1
  %a1.first.addr.1411 = getelementptr inbounds i32, ptr %a.bounds.1410, i32 0
  %a1.first.1412 = load i32, ptr %a1.first.addr.1411
  %a1.last.addr.1413 = getelementptr inbounds i32, ptr %a.bounds.1410, i32 1
  %a1.last.1414 = load i32, ptr %a1.last.addr.1413
  %a.data.1415 = extractvalue {ptr, ptr} %fat.1403, 0
  %t1416 = sext i32 %a1.first.1406 to i64
  %t1417 = sext i32 %a1.last.1408 to i64
  %t1418 = sub i64 %t1417, %t1416
  %t1419 = add i64 %t1418, 1
  %t1420 = icmp sgt i64 %t1416, %t1417
  %t1421 = select i1 %t1420, i64 0, i64 %t1419
  %t1422 = sext i32 %a1.first.1412 to i64
  %t1423 = sext i32 %a1.last.1414 to i64
  %t1424 = sub i64 %t1423, %t1422
  %t1425 = add i64 %t1424, 1
  %t1426 = icmp sgt i64 %t1422, %t1423
  %t1427 = select i1 %t1426, i64 0, i64 %t1425
  %t1428 = add i64 %t1421, %t1427
  %t1429 = icmp eq i64 %t1421, 0
  %t1430 = select i1 %t1429, i32 %a1.first.1412, i32 %a1.first.1406  ; result low (null-left → right's low)
  %t1431 = sext i32 %t1430 to i64
  %t1432 = add i64 %t1431, %t1428
  %t1433 = sub i64 %t1432, 1  ; low + total_len - 1
  %t1434 = sext i32 %a1.last.1414 to i64
  %t1435 = select i1 %t1429, i64 %t1434, i64 %t1433  ; result high (null-left → right's high)
  %t1436 = icmp ne i64 %t1428, 0
  %t1438 = sext i32 2147483647 to i64
  %t1439 = icmp sgt i64 %t1435, %t1438
  %t1440 = and i1 %t1439, %t1436  ; upper-bound check (non-null result)
  br i1 %t1440, label %L376, label %L377, !prof !0
L376:
  %t1441 = ptrtoint ptr @__exc.constraint_error to i64
  %t1442 = inttoptr i64 %t1441 to ptr
  store ptr %t1442, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t1443 = load ptr, ptr @__pending_detail
  store ptr %t1443, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L377:
  %a.block.bytes.1444 = add i64 %t1428, 8  ; bounds and elements together
  %a.bounds.1445 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1444)
          to label %L378 unwind label %L180
L378:
  %a.data.1446 = getelementptr i8, ptr %a.bounds.1445, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1446, ptr %a.data.1409, i64 %t1421, i1 false)
  %t1447 = getelementptr i8, ptr %a.data.1446, i64 %t1421
  call void @llvm.memcpy.p0.p0.i64(ptr %t1447, ptr %a.data.1415, i64 %t1427, i1 false)
  %t1448 = trunc i64 %t1435 to i32
  %a1.first.addr.1449 = getelementptr inbounds i32, ptr %a.bounds.1445, i32 0
  store i32 %t1430, ptr %a1.first.addr.1449
  %a1.last.addr.1450 = getelementptr inbounds i32, ptr %a.bounds.1445, i32 1
  store i32 %t1448, ptr %a1.last.addr.1450
  %fat.data.1451 = insertvalue {ptr, ptr} undef, ptr %a.data.1446, 0
  %fat.1452 = insertvalue {ptr, ptr} %fat.data.1451, ptr %a.bounds.1445, 1
  %t1453 = invoke i64 @sparrow__os__size_s3864825756({ptr, ptr} %fat.1452)
          to label %L379 unwind label %L180
L379:
  %t1456 = sext i32 67108864 to i64
  %t1455 = icmp sle i64 %t1453, %t1456
  %t1457 = zext i1 %t1455 to i8
  %t1458 = icmp ne i8 %t1457, 0
  br label %Landthen_merge380
Landthen_merge380:
  br label %Landthen_done374
Landthen_done374:
  %t1459 = phi i1 [ false, %Landthen_check375 ], [ %t1458, %Landthen_merge380 ]
  %t1460 = zext i1 %t1459 to i8
  %t1461 = icmp ne i8 %t1460, 0
  br i1 %t1461, label %L381, label %L382  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L381:
  ; [sparrow-http-static.adb:215:22]
  ; ASSIGN .Status :=
  %t1463 = getelementptr i8, ptr %response_s12508, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 200, ptr %t1463  ; assignment
  ; [sparrow-http-static.adb:216:22]
  ; CALL Set_Content_Type
  ; apply Set_Content_Type (procedure)
  %t1466 = load {ptr, ptr}, ptr %media_type_s12526
  invoke void @sparrow__http__responses__set_content_type_s2600652651(ptr %response_s12508, {ptr, ptr} %t1466)
          to label %L383 unwind label %L180
L383:
  ; [sparrow-http-static.adb:217:22]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t1468 = getelementptr [16 x i8], ptr @.str78, i64 0, i64 0
  %fat.data.1469 = insertvalue {ptr, ptr} undef, ptr %t1468, 0
  %fat.1470 = insertvalue {ptr, ptr} %fat.data.1469, ptr @.bnd81, 1
  %t1471 = getelementptr [4 x i8], ptr @.str79, i64 0, i64 0
  %fat.data.1472 = insertvalue {ptr, ptr} undef, ptr %t1471, 0
  %fat.1473 = insertvalue {ptr, ptr} %fat.data.1472, ptr @.bnd82, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.1470, {ptr, ptr} %fat.1473)
          to label %L384 unwind label %L180
L384:
  ; [sparrow-http-static.adb:218:22]
  ; CALL Remove_Header
  ; apply Remove_Header (procedure)
  %t1475 = getelementptr [4 x i8], ptr @.str80, i64 0, i64 0
  %fat.data.1476 = insertvalue {ptr, ptr} undef, ptr %t1475, 0
  %fat.1477 = insertvalue {ptr, ptr} %fat.data.1476, ptr @.bnd83, 1
  invoke void @sparrow__http__responses__remove_header_s2600652651(ptr %response_s12508, {ptr, ptr} %fat.1477)
          to label %L385 unwind label %L180
L385:
  ; [sparrow-http-static.adb:219:22]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t1479 = getelementptr [4 x i8], ptr @.str81, i64 0, i64 0
  %fat.data.1480 = insertvalue {ptr, ptr} undef, ptr %t1479, 0
  %fat.1481 = insertvalue {ptr, ptr} %fat.data.1480, ptr @.bnd84, 1
  %t1482 = getelementptr [2 x i8], ptr @.str82, i64 0, i64 0
  %fat.data.1483 = insertvalue {ptr, ptr} undef, ptr %t1482, 0
  %fat.1484 = insertvalue {ptr, ptr} %fat.data.1483, ptr @.bnd85, 1
  %t1485 = load {ptr, ptr}, ptr %tag_s12523
  %a.bounds.1486 = extractvalue {ptr, ptr} %fat.1484, 1
  %a1.first.addr.1487 = getelementptr inbounds i32, ptr %a.bounds.1486, i32 0
  %a1.first.1488 = load i32, ptr %a1.first.addr.1487
  %a1.last.addr.1489 = getelementptr inbounds i32, ptr %a.bounds.1486, i32 1
  %a1.last.1490 = load i32, ptr %a1.last.addr.1489
  %a.data.1491 = extractvalue {ptr, ptr} %fat.1484, 0
  %a.bounds.1492 = extractvalue {ptr, ptr} %t1485, 1
  %a1.first.addr.1493 = getelementptr inbounds i32, ptr %a.bounds.1492, i32 0
  %a1.first.1494 = load i32, ptr %a1.first.addr.1493
  %a1.last.addr.1495 = getelementptr inbounds i32, ptr %a.bounds.1492, i32 1
  %a1.last.1496 = load i32, ptr %a1.last.addr.1495
  %a.data.1497 = extractvalue {ptr, ptr} %t1485, 0
  %t1498 = sext i32 %a1.first.1488 to i64
  %t1499 = sext i32 %a1.last.1490 to i64
  %t1500 = sub i64 %t1499, %t1498
  %t1501 = add i64 %t1500, 1
  %t1502 = icmp sgt i64 %t1498, %t1499
  %t1503 = select i1 %t1502, i64 0, i64 %t1501
  %t1504 = sext i32 %a1.first.1494 to i64
  %t1505 = sext i32 %a1.last.1496 to i64
  %t1506 = sub i64 %t1505, %t1504
  %t1507 = add i64 %t1506, 1
  %t1508 = icmp sgt i64 %t1504, %t1505
  %t1509 = select i1 %t1508, i64 0, i64 %t1507
  %t1510 = add i64 %t1503, %t1509
  %t1511 = icmp eq i64 %t1503, 0
  %t1512 = select i1 %t1511, i32 %a1.first.1494, i32 %a1.first.1488  ; result low (null-left → right's low)
  %t1513 = sext i32 %t1512 to i64
  %t1514 = add i64 %t1513, %t1510
  %t1515 = sub i64 %t1514, 1  ; low + total_len - 1
  %t1516 = sext i32 %a1.last.1496 to i64
  %t1517 = select i1 %t1511, i64 %t1516, i64 %t1515  ; result high (null-left → right's high)
  %t1518 = icmp ne i64 %t1510, 0
  %t1520 = sext i32 2147483647 to i64
  %t1521 = icmp sgt i64 %t1517, %t1520
  %t1522 = and i1 %t1521, %t1518  ; upper-bound check (non-null result)
  br i1 %t1522, label %L386, label %L387, !prof !0
L386:
  %t1523 = ptrtoint ptr @__exc.constraint_error to i64
  %t1524 = inttoptr i64 %t1523 to ptr
  store ptr %t1524, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t1525 = load ptr, ptr @__pending_detail
  store ptr %t1525, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L387:
  %a.block.bytes.1526 = add i64 %t1510, 8  ; bounds and elements together
  %a.bounds.1527 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1526)
          to label %L388 unwind label %L180
L388:
  %a.data.1528 = getelementptr i8, ptr %a.bounds.1527, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1528, ptr %a.data.1491, i64 %t1503, i1 false)
  %t1529 = getelementptr i8, ptr %a.data.1528, i64 %t1503
  call void @llvm.memcpy.p0.p0.i64(ptr %t1529, ptr %a.data.1497, i64 %t1509, i1 false)
  %t1530 = trunc i64 %t1517 to i32
  %a1.first.addr.1531 = getelementptr inbounds i32, ptr %a.bounds.1527, i32 0
  store i32 %t1512, ptr %a1.first.addr.1531
  %a1.last.addr.1532 = getelementptr inbounds i32, ptr %a.bounds.1527, i32 1
  store i32 %t1530, ptr %a1.last.addr.1532
  %fat.data.1533 = insertvalue {ptr, ptr} undef, ptr %a.data.1528, 0
  %fat.1534 = insertvalue {ptr, ptr} %fat.data.1533, ptr %a.bounds.1527, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12508, {ptr, ptr} %fat.1481, {ptr, ptr} %fat.1534)
          to label %L389 unwind label %L180
L389:
  ; [sparrow-http-static.adb:220:22]
  ; CALL Read
  ; apply Read (procedure)
  %t1535 = load {ptr, ptr}, ptr %full_s12520
  %t1536 = getelementptr [3 x i8], ptr @.str83, i64 0, i64 0
  %fat.data.1537 = insertvalue {ptr, ptr} undef, ptr %t1536, 0
  %fat.1538 = insertvalue {ptr, ptr} %fat.data.1537, ptr @.bnd86, 1
  %a.bounds.1539 = extractvalue {ptr, ptr} %t1535, 1
  %a1.first.addr.1540 = getelementptr inbounds i32, ptr %a.bounds.1539, i32 0
  %a1.first.1541 = load i32, ptr %a1.first.addr.1540
  %a1.last.addr.1542 = getelementptr inbounds i32, ptr %a.bounds.1539, i32 1
  %a1.last.1543 = load i32, ptr %a1.last.addr.1542
  %a.data.1544 = extractvalue {ptr, ptr} %t1535, 0
  %a.bounds.1545 = extractvalue {ptr, ptr} %fat.1538, 1
  %a1.first.addr.1546 = getelementptr inbounds i32, ptr %a.bounds.1545, i32 0
  %a1.first.1547 = load i32, ptr %a1.first.addr.1546
  %a1.last.addr.1548 = getelementptr inbounds i32, ptr %a.bounds.1545, i32 1
  %a1.last.1549 = load i32, ptr %a1.last.addr.1548
  %a.data.1550 = extractvalue {ptr, ptr} %fat.1538, 0
  %t1551 = sext i32 %a1.first.1541 to i64
  %t1552 = sext i32 %a1.last.1543 to i64
  %t1553 = sub i64 %t1552, %t1551
  %t1554 = add i64 %t1553, 1
  %t1555 = icmp sgt i64 %t1551, %t1552
  %t1556 = select i1 %t1555, i64 0, i64 %t1554
  %t1557 = sext i32 %a1.first.1547 to i64
  %t1558 = sext i32 %a1.last.1549 to i64
  %t1559 = sub i64 %t1558, %t1557
  %t1560 = add i64 %t1559, 1
  %t1561 = icmp sgt i64 %t1557, %t1558
  %t1562 = select i1 %t1561, i64 0, i64 %t1560
  %t1563 = add i64 %t1556, %t1562
  %t1564 = icmp eq i64 %t1556, 0
  %t1565 = select i1 %t1564, i32 %a1.first.1547, i32 %a1.first.1541  ; result low (null-left → right's low)
  %t1566 = sext i32 %t1565 to i64
  %t1567 = add i64 %t1566, %t1563
  %t1568 = sub i64 %t1567, 1  ; low + total_len - 1
  %t1569 = sext i32 %a1.last.1549 to i64
  %t1570 = select i1 %t1564, i64 %t1569, i64 %t1568  ; result high (null-left → right's high)
  %t1571 = icmp ne i64 %t1563, 0
  %t1573 = sext i32 2147483647 to i64
  %t1574 = icmp sgt i64 %t1570, %t1573
  %t1575 = and i1 %t1574, %t1571  ; upper-bound check (non-null result)
  br i1 %t1575, label %L390, label %L391, !prof !0
L390:
  %t1576 = ptrtoint ptr @__exc.constraint_error to i64
  %t1577 = inttoptr i64 %t1576 to ptr
  store ptr %t1577, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t1578 = load ptr, ptr @__pending_detail
  store ptr %t1578, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L391:
  %a.block.bytes.1579 = add i64 %t1563, 8  ; bounds and elements together
  %a.bounds.1580 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1579)
          to label %L392 unwind label %L180
L392:
  %a.data.1581 = getelementptr i8, ptr %a.bounds.1580, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1581, ptr %a.data.1544, i64 %t1556, i1 false)
  %t1582 = getelementptr i8, ptr %a.data.1581, i64 %t1556
  call void @llvm.memcpy.p0.p0.i64(ptr %t1582, ptr %a.data.1550, i64 %t1562, i1 false)
  %t1583 = trunc i64 %t1570 to i32
  %a1.first.addr.1584 = getelementptr inbounds i32, ptr %a.bounds.1580, i32 0
  store i32 %t1565, ptr %a1.first.addr.1584
  %a1.last.addr.1585 = getelementptr inbounds i32, ptr %a.bounds.1580, i32 1
  store i32 %t1583, ptr %a1.last.addr.1585
  %fat.data.1586 = insertvalue {ptr, ptr} undef, ptr %a.data.1581, 0
  %fat.1587 = insertvalue {ptr, ptr} %fat.data.1586, ptr %a.bounds.1580, 1
  %t1588 = add i32 0, 0
  %t1589 = sext i32 %t1588 to i64
  ; apply NATURAL (type conversion)
  ; apply Size (function)
  %t1590 = load {ptr, ptr}, ptr %full_s12520
  %t1591 = getelementptr [3 x i8], ptr @.str84, i64 0, i64 0
  %fat.data.1592 = insertvalue {ptr, ptr} undef, ptr %t1591, 0
  %fat.1593 = insertvalue {ptr, ptr} %fat.data.1592, ptr @.bnd87, 1
  %a.bounds.1594 = extractvalue {ptr, ptr} %t1590, 1
  %a1.first.addr.1595 = getelementptr inbounds i32, ptr %a.bounds.1594, i32 0
  %a1.first.1596 = load i32, ptr %a1.first.addr.1595
  %a1.last.addr.1597 = getelementptr inbounds i32, ptr %a.bounds.1594, i32 1
  %a1.last.1598 = load i32, ptr %a1.last.addr.1597
  %a.data.1599 = extractvalue {ptr, ptr} %t1590, 0
  %a.bounds.1600 = extractvalue {ptr, ptr} %fat.1593, 1
  %a1.first.addr.1601 = getelementptr inbounds i32, ptr %a.bounds.1600, i32 0
  %a1.first.1602 = load i32, ptr %a1.first.addr.1601
  %a1.last.addr.1603 = getelementptr inbounds i32, ptr %a.bounds.1600, i32 1
  %a1.last.1604 = load i32, ptr %a1.last.addr.1603
  %a.data.1605 = extractvalue {ptr, ptr} %fat.1593, 0
  %t1606 = sext i32 %a1.first.1596 to i64
  %t1607 = sext i32 %a1.last.1598 to i64
  %t1608 = sub i64 %t1607, %t1606
  %t1609 = add i64 %t1608, 1
  %t1610 = icmp sgt i64 %t1606, %t1607
  %t1611 = select i1 %t1610, i64 0, i64 %t1609
  %t1612 = sext i32 %a1.first.1602 to i64
  %t1613 = sext i32 %a1.last.1604 to i64
  %t1614 = sub i64 %t1613, %t1612
  %t1615 = add i64 %t1614, 1
  %t1616 = icmp sgt i64 %t1612, %t1613
  %t1617 = select i1 %t1616, i64 0, i64 %t1615
  %t1618 = add i64 %t1611, %t1617
  %t1619 = icmp eq i64 %t1611, 0
  %t1620 = select i1 %t1619, i32 %a1.first.1602, i32 %a1.first.1596  ; result low (null-left → right's low)
  %t1621 = sext i32 %t1620 to i64
  %t1622 = add i64 %t1621, %t1618
  %t1623 = sub i64 %t1622, 1  ; low + total_len - 1
  %t1624 = sext i32 %a1.last.1604 to i64
  %t1625 = select i1 %t1619, i64 %t1624, i64 %t1623  ; result high (null-left → right's high)
  %t1626 = icmp ne i64 %t1618, 0
  %t1628 = sext i32 2147483647 to i64
  %t1629 = icmp sgt i64 %t1625, %t1628
  %t1630 = and i1 %t1629, %t1626  ; upper-bound check (non-null result)
  br i1 %t1630, label %L393, label %L394, !prof !0
L393:
  %t1631 = ptrtoint ptr @__exc.constraint_error to i64
  %t1632 = inttoptr i64 %t1631 to ptr
  store ptr %t1632, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t1633 = load ptr, ptr @__pending_detail
  store ptr %t1633, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L394:
  %a.block.bytes.1634 = add i64 %t1618, 8  ; bounds and elements together
  %a.bounds.1635 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1634)
          to label %L395 unwind label %L180
L395:
  %a.data.1636 = getelementptr i8, ptr %a.bounds.1635, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1636, ptr %a.data.1599, i64 %t1611, i1 false)
  %t1637 = getelementptr i8, ptr %a.data.1636, i64 %t1611
  call void @llvm.memcpy.p0.p0.i64(ptr %t1637, ptr %a.data.1605, i64 %t1617, i1 false)
  %t1638 = trunc i64 %t1625 to i32
  %a1.first.addr.1639 = getelementptr inbounds i32, ptr %a.bounds.1635, i32 0
  store i32 %t1620, ptr %a1.first.addr.1639
  %a1.last.addr.1640 = getelementptr inbounds i32, ptr %a.bounds.1635, i32 1
  store i32 %t1638, ptr %a1.last.addr.1640
  %fat.data.1641 = insertvalue {ptr, ptr} undef, ptr %a.data.1636, 0
  %fat.1642 = insertvalue {ptr, ptr} %fat.data.1641, ptr %a.bounds.1635, 1
  %t1643 = invoke i64 @sparrow__os__size_s3864825756({ptr, ptr} %fat.1642)
          to label %L396 unwind label %L180
L396:
  %t1646 = sext i32 0 to i64
  %t1647 = sext i32 2147483647 to i64
  %t1648 = icmp sge i64 %t1643, %t1646
  %t1649 = icmp sle i64 %t1643, %t1647
  %t1650 = and i1 %t1648, %t1649
  br i1 %t1650, label %L398, label %L397, !prof !1
L397:
  %t1651 = ptrtoint ptr @__exc.constraint_error to i64
  %t1652 = inttoptr i64 %t1651 to ptr
  store ptr %t1652, ptr @__current_exception  ; bound check
  %t1653 = load ptr, ptr @__pending_detail
  store ptr %t1653, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L398:
  %t1654 = trunc i64 %t1643 to i32
  invoke void @read_s12514(ptr %__frame_base, {ptr, ptr} %fat.1587, i64 %t1589, i32 %t1654)
          to label %L399 unwind label %L180
L399:
  br label %L358

  ; -- ELSIF #1
  ; [sparrow-http-static.adb:221:19]
L382:
  %t1655 = load i64, ptr %length_s12521
  %t1658 = sext i32 67108864 to i64
  %t1657 = icmp sgt i64 %t1655, %t1658
  %t1659 = zext i1 %t1657 to i8
  %t1660 = icmp ne i8 %t1659, 0
  br i1 %t1660, label %L400, label %L401  ; ELSIF cond
L400:
  ; [sparrow-http-static.adb:222:22]
  ; CALL Fail
  ; apply Fail (procedure)
  invoke void @sparrow__http__responses__fail_s3285478788(ptr %response_s12508, i16 404)
          to label %L402 unwind label %L180
L402:
  br label %L358
L401:
  ; -- ELSE branch
  ; [sparrow-http-static.adb:224:22]
  ; ASSIGN .Status :=
  %t1664 = getelementptr i8, ptr %response_s12508, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 200, ptr %t1664  ; assignment
  ; [sparrow-http-static.adb:225:22]
  ; CALL Set_Content_Type
  ; apply Set_Content_Type (procedure)
  %t1667 = load {ptr, ptr}, ptr %media_type_s12526
  invoke void @sparrow__http__responses__set_content_type_s2600652651(ptr %response_s12508, {ptr, ptr} %t1667)
          to label %L403 unwind label %L180
L403:
  ; [sparrow-http-static.adb:226:22]
  ; CALL Read
  ; apply Read (procedure)
  %t1668 = load {ptr, ptr}, ptr %full_s12520
  %t1669 = add i32 0, 0
  %t1670 = sext i32 %t1669 to i64
  ; apply NATURAL (type conversion)
  %t1671 = load i64, ptr %length_s12521
  %t1674 = sext i32 0 to i64
  %t1675 = sext i32 2147483647 to i64
  %t1676 = icmp sge i64 %t1671, %t1674
  %t1677 = icmp sle i64 %t1671, %t1675
  %t1678 = and i1 %t1676, %t1677
  br i1 %t1678, label %L405, label %L404, !prof !1
L404:
  %t1679 = ptrtoint ptr @__exc.constraint_error to i64
  %t1680 = inttoptr i64 %t1679 to ptr
  store ptr %t1680, ptr @__current_exception  ; bound check
  %t1681 = load ptr, ptr @__pending_detail
  store ptr %t1681, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L179
L405:
  %t1682 = trunc i64 %t1671 to i32
  invoke void @read_s12514(ptr %__frame_base, {ptr, ptr} %t1668, i64 %t1670, i32 %t1682)
          to label %L406 unwind label %L180
L406:
  br label %L358
  ; -- END IF
L358:
  br label %L333
  ; -- END CASE (L333)
L333:
  %ss.mark.held.1683 = load { ptr, i64, i64 }, ptr %ss.mark.346
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1683)  ; secondary stack master left
  %ss.mark.held.1684 = load { ptr, i64, i64 }, ptr %ss.mark.148
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1684)  ; secondary stack master left
  ; -- normal exit: leave the protected frame
  br label %L176
L180:
  %t1685 = landingpad { ptr, i32 }
          cleanup
  br label %L179
L178:
  ; -- EXCEPTION handler entry (L178)
  %t1686 = call i64 @__ada_current_exception()
  %t1687 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  %t1688 = icmp eq i64 %t1686, %t1687
  br i1 %t1688, label %L408, label %L407
L408:
  ; [sparrow-http-static.adb:233:10]
  ; CALL Clear
  ; apply Clear (procedure)
  call void @sparrow__http__responses__clear_s4078500789(ptr %response_s12508)
  ; [sparrow-http-static.adb:234:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__responses__fail_s3285478788(ptr %response_s12508, i16 404)
  br label %L176
L407:
  call void @__ada_reraise()
  unreachable
L176:
  %ss.mark.held.1692 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1692)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Read (nested)
  ; [sparrow-http-static.adb:105:7]
; ============================================================
define internal void @read_s12514(ptr %__parent_frame, {ptr, ptr} %p0, i64 %p1, i32 %p2) {
entry:
  %path_s12515 = alloca {ptr, ptr}
  %from_s12516 = alloca i64
  %count_s12517 = alloca i32
  %got_s12518 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L410, label %L409, !prof !1  ; stack extent probe
L409:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L410
L410:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.response_s12508 = load ptr, ptr %t5
  store {ptr, ptr} %p0, ptr %path_s12515
  store i64 %p1, ptr %from_s12516
  store i32 %p2, ptr %count_s12517
  ; [sparrow-http-static.adb:106:10]
  ; VAR Got : i32
  ; [sparrow-http-static.adb:108:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t7 = getelementptr i8, ptr %__frame.response_s12508, i64 23  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t7)
  ; [sparrow-http-static.adb:109:10]
  ; IF statement
  ; -- evaluate condition
  %t8 = load i32, ptr %count_s12517
  %t9 = add i32 0, 0
  %t10 = icmp eq i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L412, label %L413  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L412:
  ; [sparrow-http-static.adb:110:13]
  ; RETURN from Read
  ret void
L413:
  br label %L411
  ; -- END IF
L411:
  ; [sparrow-http-static.adb:112:10]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t14 = getelementptr i8, ptr %__frame.response_s12508, i64 23  ; field
  %t15 = load i32, ptr %count_s12517
  call void @sparrow__buffers__reserve_s2906297748(ptr %t14, i32 %t15)
  ; [sparrow-http-static.adb:113:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t17 = getelementptr i8, ptr %__frame.response_s12508, i64 23  ; field
  %t18 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t17)
  %t19 = load i32, ptr %count_s12517
  %t20 = icmp slt i32 %t18, %t19
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L415, label %L416  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L415:
  ; [sparrow-http-static.adb:114:13]
  ; RAISE storage_error
  %t23 = getelementptr [32 x i8], ptr @.str85, i64 0, i64 0
  store ptr %t23, ptr @__pending_detail  ; the next raise's message
  %t24 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t24)  ; raise statement
  unreachable
L416:
  br label %L414
  ; -- END IF
L414:
  ; [sparrow-http-static.adb:116:10]
  ; ASSIGN Got :=
  ; apply Read_Part (function)
  %t25 = load {ptr, ptr}, ptr %path_s12515
  %t26 = load i64, ptr %from_s12516
  %t29 = getelementptr i8, ptr %__frame.response_s12508, i64 23  ; field
  %t30 = getelementptr i8, ptr %t29, i64 0  ; field
  %t31 = load {ptr, ptr}, ptr %t30  ; .Data
  %a.data = extractvalue {ptr, ptr} %t31, 0
  %a.bounds = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = icmp eq ptr %a.data, null
  br i1 %t38, label %L417, label %L418, !prof !0
L417:
  br label %L419
L419:
  %t39 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t39)  ; access check (null dereference)
  unreachable
L418:
  %t40 = add i32 0, 1
  %a.last = sext i32 %t40 to i64
  %t42 = sext i32 %a1.first to i64
  %t43 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t42  ; index - first
  %t45 = sub i64 %t43, %t42
  %t46 = add i64 %t45, 1
  %t47 = icmp slt i64 %t46, 1
  %index.room = select i1 %t47, i64 0, i64 %t46  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L420, label %L421, !prof !0
L420:
  br label %L419  ; index check failed
L421:
  %t50 = sext i32 %t40 to i64
  %t51 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t50, %t51  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t27 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  %t54 = load i32, ptr %count_s12517
  %t55 = call i32 @sparrow__os__read_part_s4114207478({ptr, ptr} %t25, i64 %t26, i64 %t27, i32 %t54)
  store i32 %t55, ptr %got_s12518  ; assignment
  ; [sparrow-http-static.adb:117:10]
  ; CALL Extend
  ; apply Extend (procedure)
  %t58 = getelementptr i8, ptr %__frame.response_s12508, i64 23  ; field
  %t59 = load i32, ptr %got_s12518
  call void @sparrow__buffers__extend_s2906297748(ptr %t58, i32 %t59)
  ret void
}


; ============================================================
; PROCEDURE Answer
  ; [sparrow-http-static.adb:247:4]
; ============================================================
define void @sparrow__http__static__answer_s4200349548(ptr nonnull readonly nocapture dereferenceable(36) %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L423, label %L422, !prof !1  ; stack extent probe
L422:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L423
L423:
  %this_s12534 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %request_s12535 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12536 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-static.adb:248:7]
  ; CALL Serve_File
  ; apply Serve_File (procedure)
  %t10 = getelementptr i8, ptr %this_s12534, i64 0  ; field
  %t11 = load {ptr, ptr}, ptr %t10  ; .Root
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %t14 = icmp eq ptr %a.data, null
  br i1 %t14, label %L424, label %L425, !prof !0
L424:
  br label %L426
L426:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; access check (null dereference)
  unreachable
L425:
  ; apply Parameter (function)
  %t18 = getelementptr i8, ptr %this_s12534, i64 16  ; field
  %t19 = load {ptr, ptr}, ptr %t18  ; .Capture
  %a.data.21 = extractvalue {ptr, ptr} %t19, 0
  %t22 = icmp eq ptr %a.data.21, null
  br i1 %t22, label %L427, label %L428, !prof !0
L427:
  br label %L426  ; access check (null dereference)
L428:
  %t23 = call {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr %request_s12535, {ptr, ptr} %t19)
  %t25 = getelementptr i8, ptr %this_s12534, i64 32  ; field
  %t26 = load i32, ptr %t25  ; .Max_Age
  call void @sparrow__http__static__serve_file_s3232583646(ptr %request_s12535, ptr %response_s12536, {ptr, ptr} %t11, {ptr, ptr} %t23, i32 %t26)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Route
  ; [sparrow-http-routers.adb:24:7]
; ============================================================
define i320 @sparrow__http__static__folder_routes__route_s4087253685(ptr nonnull readonly nocapture dereferenceable(36) %p0) {
entry:
  %copy_s12548 = alloca ptr, align 8
  %t9 = alloca [40 x i8]  ; record aggregate
  %this_s12547 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:25:10]
  ; CONST Copy : ptr
  %t6 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__http__static__folder_routes__ptr_state, i64 36)  ; collection pool
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %this_s12547, i64 36, i1 false)
  store ptr %t6, ptr %copy_s12548
  ; [sparrow-http-routers.adb:27:10]
  ; RETURN from Route
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t11 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t11, ptr %t10
  %t12 = getelementptr i8, ptr %t9, i64 16  ; field
  %t13 = getelementptr i8, ptr @sparrow__http__static__folder_routes__run_s3868996537.link, i64 0  ; 'Access
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr null, 1
  store {ptr, ptr} %fat, ptr %t12
  %t16 = getelementptr i8, ptr %t9, i64 32  ; field
  %t18 = load ptr, ptr %copy_s12548
  %t19 = icmp eq ptr %t18, null
  br i1 %t19, label %L431, label %L432, !prof !0
L431:
  br label %L433
L433:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; access check (null dereference)
  unreachable
L432:
  %t17 = ptrtoint ptr %t18 to i64  ; 'ADDRESS (component)
  store i64 %t17, ptr %t16
  %t21 = load i320, ptr %t9, align 1  ; the result travels in registers
  ret i320 %t21
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-http-routers.adb:30:7]
; ============================================================
define void @sparrow__http__static__folder_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
entry:
  %context_s12549 = alloca i64
  %t6 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L435, label %L434, !prof !1  ; stack extent probe
L434:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L435
L435:
  store i64 %p0, ptr %context_s12549
  %request_s12550 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %response_s12551 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-routers.adb:31:10]
  ; CALL Answer
  ; apply Answer (procedure)
  ; apply To_State (function)
  %t5 = load i64, ptr %context_s12549
  store i64 %t5, ptr %t6  ; UC src
  %t7 = load ptr, ptr %t6  ; UC dst
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L436, label %L437, !prof !0
L436:
  br label %L438
L438:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L437:
  call void @sparrow__http__static__answer_s4200349548(ptr %t7, ptr %request_s12550, ptr %response_s12551)
  ret void
}


; Package body elaboration
define void @sparrow__http__static__folder_routes___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__static__folder_routes__route_s4087253685.elab  ; Route body elaborated
  store i1 true, ptr @sparrow__http__static__folder_routes__run_s3868996537.elab  ; Run body elaborated
  store i1 true, ptr @sparrow__http__static__folder_routes.elab  ; Folder_Routes body elaborated
  ret void
}


; ============================================================
; FUNCTION Folder
  ; [sparrow-http-static.adb:253:4]
; ============================================================
define i320 @sparrow__http__static__folder_s2813941497({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2) inlinehint {
entry:
  %root_s12552 = alloca {ptr, ptr}
  %capture_s12553 = alloca {ptr, ptr}
  %max_age_s12554 = alloca i32
  %t5 = alloca [36 x i8]  ; record aggregate
  %t74 = alloca i320, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L442, label %L441, !prof !1  ; stack extent probe
L441:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L442
L442:
  store {ptr, ptr} %p0, ptr %root_s12552
  store {ptr, ptr} %p1, ptr %capture_s12553
  store i32 %p2, ptr %max_age_s12554
  ; [sparrow-http-static.adb:254:27]
  ; RETURN from Folder
  ; apply Route (function)
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t7 = load {ptr, ptr}, ptr %root_s12552
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t13, label %L443, label %L444
L444:
  %t16 = icmp sge i32 %a1.first, 1
  %t17 = icmp sle i32 %a1.first, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L446, label %L445, !prof !1
L445:
  br label %L447
L447:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; bound check
  unreachable
L446:
  %t22 = icmp sge i32 %a1.last, 1
  %t23 = icmp sle i32 %a1.last, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L449, label %L448, !prof !1
L448:
  br label %L447  ; bound check
L449:
  br label %L443
L443:
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %t32 = add i64 %t30, 8  ; the bounds lead the elements
  %t33 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t32)  ; collection pool
  %t34 = getelementptr i8, ptr %t33, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t34, ptr %a.data, i64 %t30, i1 false)
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %t33, i32 0
  store i32 %a1.first, ptr %a1.first.addr.35
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %t33, i32 1
  store i32 %a1.last, ptr %a1.last.addr.36
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t34, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t33, 1
  store {ptr, ptr} %fat, ptr %t6
  %t39 = getelementptr i8, ptr %t5, i64 16  ; field
  %t40 = load {ptr, ptr}, ptr %capture_s12553
  %a.bounds.41 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t46 = icmp sgt i32 %a1.first.43, %a1.last.45
  br i1 %t46, label %L450, label %L451
L451:
  %t49 = icmp sge i32 %a1.first.43, 1
  %t50 = icmp sle i32 %a1.first.43, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L453, label %L452, !prof !1
L452:
  br label %L447  ; bound check
L453:
  %t54 = icmp sge i32 %a1.last.45, 1
  %t55 = icmp sle i32 %a1.last.45, 2147483647
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L455, label %L454, !prof !1
L454:
  br label %L447  ; bound check
L455:
  br label %L450
L450:
  %t57 = sext i32 %a1.first.43 to i64
  %t58 = sext i32 %a1.last.45 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %a.data.63 = extractvalue {ptr, ptr} %t40, 0
  %t64 = add i64 %t62, 8  ; the bounds lead the elements
  %t65 = call ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t64)  ; collection pool
  %t66 = getelementptr i8, ptr %t65, i64 8  ; past the bounds
  call void @llvm.memcpy.p0.p0.i64(ptr %t66, ptr %a.data.63, i64 %t62, i1 false)
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %t65, i32 0
  store i32 %a1.first.43, ptr %a1.first.addr.67
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %t65, i32 1
  store i32 %a1.last.45, ptr %a1.last.addr.68
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr %t65, 1
  store {ptr, ptr} %fat.70, ptr %t39
  %t71 = getelementptr i8, ptr %t5, i64 32  ; field
  %t72 = load i32, ptr %max_age_s12554
  store i32 %t72, ptr %t71
  %t73 = call i320 @sparrow__http__static__folder_routes__route_s4087253685(ptr %t5)
  store i320 %t73, ptr %t74, align 8
  %t75 = load i320, ptr %t74, align 1  ; the result travels in registers
  ret i320 %t75
}


; Package body elaboration
define void @sparrow__http__static___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L457, label %L456, !prof !1  ; stack extent probe
L456:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L457
L457:
  store i1 true, ptr @sparrow__http__static__media_type_of_s2511072277.elab  ; Media_Type_Of body elaborated
  store i1 true, ptr @sparrow__http__static__is_safe_path_s3862502820.elab  ; Is_Safe_Path body elaborated
  store i1 true, ptr @sparrow__http__static__serve_file_s3232583646.elab  ; Serve_File body elaborated
  call void @sparrow__http__static__folder_routes___elab()  ; nested package body
  store i1 true, ptr @sparrow__http__static__folder_s2813941497.elab  ; Folder body elaborated
  store i1 true, ptr @sparrow__http__static.elab  ; Static body elaborated
  ret void
}


; String constants
@sparrow__http__static.elab = linkonce_odr global i1 false
@sparrow__http__static__media_type_of_s2511072277.elab = linkonce_odr global i1 false
@sparrow__http__static__is_safe_path_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__static__serve_file_s3232583646.elab = linkonce_odr global i1 false
@sparrow__http__static__folder_s2813941497.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [24 x i8] c"application/octet-stream", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@ext_s12500.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [4 x i8] c"html", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [3 x i8] c"htm", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [3 x i8] c"css", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [23 x i8] c"text/css; charset=utf-8", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [2 x i8] c"js", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [3 x i8] c"mjs", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [30 x i8] c"text/javascript; charset=utf-8", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [4 x i8] c"json", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [3 x i8] c"map", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [3 x i8] c"txt", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [3 x i8] c"csv", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [23 x i8] c"text/csv; charset=utf-8", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [3 x i8] c"xml", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [15 x i8] c"application/xml", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [3 x i8] c"svg", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [13 x i8] c"image/svg+xml", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [3 x i8] c"png", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [9 x i8] c"image/png", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [3 x i8] c"jpg", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [4 x i8] c"jpeg", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [10 x i8] c"image/jpeg", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [3 x i8] c"gif", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [9 x i8] c"image/gif", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [4 x i8] c"webp", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [10 x i8] c"image/webp", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [4 x i8] c"avif", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [10 x i8] c"image/avif", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [3 x i8] c"ico", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [12 x i8] c"image/x-icon", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [5 x i8] c"woff2", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [10 x i8] c"font/woff2", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [4 x i8] c"woff", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [9 x i8] c"font/woff", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [4 x i8] c"wasm", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [16 x i8] c"application/wasm", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [3 x i8] c"pdf", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [15 x i8] c"application/pdf", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [3 x i8] c"mp4", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [9 x i8] c"video/mp4", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [4 x i8] c"webm", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [10 x i8] c"video/webm", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [3 x i8] c"mp3", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [10 x i8] c"audio/mpeg", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [24 x i8] c"application/octet-stream", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [10 x i8] c"index.html", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@read_s12514.elab = linkonce_odr global i1 false
@.str47 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [13 x i8] c"If-None-Match", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [13 x i8] c"Last-Modified", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [13 x i8] c"Cache-Control", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [8 x i8] c"no-cache", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [16 x i8] c"public, max-age=", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [22 x i8] c"X-Content-Type-Options", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [7 x i8] c"nosniff", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [13 x i8] c"Accept-Ranges", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [5 x i8] c"bytes", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [4 x i8] c"Vary", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [15 x i8] c"Accept-Encoding", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [17 x i8] c"If-Modified-Since", align 2
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [2 x i8] c"W/", align 2
@.bnd66 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str64 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd67 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str65 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd68 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str66 = private unnamed_addr constant [2 x i8] c"W/", align 2
@.bnd69 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str67 = private unnamed_addr constant [5 x i8] c"Range", align 2
@.bnd70 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str68 = private unnamed_addr constant [8 x i8] c"If-Range", align 2
@.bnd71 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str69 = private unnamed_addr constant [13 x i8] c"Content-Range", align 2
@.bnd72 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str70 = private unnamed_addr constant [8 x i8] c"bytes */", align 2
@.bnd73 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str71 = private unnamed_addr constant [13 x i8] c"Content-Range", align 2
@.bnd74 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str72 = private unnamed_addr constant [6 x i8] c"bytes ", align 2
@.bnd75 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str73 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd76 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str74 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd77 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str75 = private unnamed_addr constant [15 x i8] c"Accept-Encoding", align 2
@.bnd78 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str76 = private unnamed_addr constant [3 x i8] c".gz", align 2
@.bnd79 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str77 = private unnamed_addr constant [3 x i8] c".gz", align 2
@.bnd80 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str78 = private unnamed_addr constant [16 x i8] c"Content-Encoding", align 2
@.bnd81 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str79 = private unnamed_addr constant [4 x i8] c"gzip", align 2
@.bnd82 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str80 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd83 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str81 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd84 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str82 = private unnamed_addr constant [2 x i8] c"W/", align 2
@.bnd85 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str83 = private unnamed_addr constant [3 x i8] c".gz", align 2
@.bnd86 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str84 = private unnamed_addr constant [3 x i8] c".gz", align 2
@.bnd87 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str85 = private unnamed_addr constant [32 x i8] c"a file too large for a response\00", align 2
@sparrow__http__static__answer_s4200349548.elab = linkonce_odr global i1 false
@sparrow__http__static__folder_routes__route_s4087253685.elab = linkonce_odr global i1 false
@sparrow__http__static__folder_routes__run_s3868996537.elab = linkonce_odr global i1 false
@sparrow__http__static__folder_routes.elab = linkonce_odr global i1 false
@__ada_pool.sparrow__http__static__folder_routes__ptr_state = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__http__static__folder_routes__ptr_state
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str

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
  br i1 %stack.fits, label %L857, label %L856, !prof !1  ; stack extent probe
L856:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L857
L857:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L859, label %L858, !prof !1
L858:
  br label %L860
L860:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L859:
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
@sparrow__http__text_html = external global {ptr, ptr}  ; SEPARATE-boundary data
@sparrow__http__application_json = external global {ptr, ptr}  ; SEPARATE-boundary data
@sparrow__http__text_plain = external global {ptr, ptr}  ; SEPARATE-boundary data
declare void @sparrow__http__responses__fail_s3285478788(ptr nonnull dereferenceable(51), i16)  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__redirect_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__set_header_s3016099915(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__remove_header_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})  ; SEPARATE-boundary callee
declare i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651))  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__set_content_type_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__clear_s4078500789(ptr nonnull dereferenceable(51))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__buffers__capacity_s2381659130(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__http__static__folder_routes__answer_s4200349548(ptr nonnull readonly nocapture dereferenceable(36), ptr nonnull readonly dereferenceable(1651), ptr nonnull noalias dereferenceable(51))  ; SEPARATE-boundary callee
define linkonce_odr void @sparrow__http__static__folder_routes__run_s3868996537.link(ptr %__parent_frame, i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2) {
  tail call void @sparrow__http__static__folder_routes__run_s3868996537(i64 %p0, ptr nonnull readonly dereferenceable(1651) %p1, ptr nonnull noalias dereferenceable(51) %p2)
  ret void
}
!7 = !{i8 0, i8 2}
!8 = !{i8 0, i8 3}
