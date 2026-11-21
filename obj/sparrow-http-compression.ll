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
declare void @llvm.stackrestore.p0 (ptr)
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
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

define linkonce_odr void @__ada_reraise_occurrence(ptr %x) uwtable noinline cold {
entry:
  %id = load i64, ptr %x, align 1
  %null = icmp eq i64 %id, 0
  br i1 %null, label %none, label %live
none:
  ret void
live:
  %detail_at = getelementptr i8, ptr %x, i64 8
  %detail_word = load i64, ptr %detail_at, align 1
  %kept = icmp ne i64 %detail_word, 0
  br i1 %kept, label %shared, label %held
shared:
  %detail = inttoptr i64 %detail_word to ptr
  store ptr %detail, ptr @__pending_detail
  br label %raise
held:
  %length_at = getelementptr i8, ptr %x, i64 16
  %length32 = load i32, ptr %length_at, align 1
  %length = sext i32 %length32 to i64
  %text_at = getelementptr i8, ptr %x, i64 20
  call void @__ada_pend_text(ptr %text_at, i64 %length)
  br label %raise
raise:
  tail call void @__ada_raise(i64 %id)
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

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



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
declare void @sparrow__gzip__compress_s3769884093(ptr nonnull dereferenceable(262144), {ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i32)
declare i32 @sparrow__gzip__crc_32_s3605693149({ptr, ptr}, i32)
declare void @sparrow__http__compression__pool__take_s3610405012(ptr nonnull dereferenceable(8))
declare void @sparrow__http__compression__pool__give_s3610405012(ptr nonnull dereferenceable(8))
declare void @sparrow__http__compression__pool__discard_s3610405012(ptr nonnull dereferenceable(8))
declare void @sparrow__http__compression__pool__draw_padding_s2168691578(ptr nonnull dereferenceable(262168), ptr nonnull dereferenceable(4))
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

  ; [sparrow-http-compression.ads:27:4]
  ; CONST Minimum_Length : i32

; ============================================================
; FUNCTION Lower
  ; [sparrow-http-compression.adb:9:4]
; ============================================================
define i8 @sparrow__http__compression__lower_s3252237061(i8 %p0) inlinehint {
entry:
  %item_s12338 = alloca i8
  store i8 %p0, ptr %item_s12338
  ; [sparrow-http-compression.adb:10:7]
  ; RETURN from Lower
  ; [sparrow-http-compression.adb:10:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i8, ptr %item_s12338
  %t6 = add i8 0, 65
  %t7 = add i8 0, 90
  %t8 = zext i8 %t5 to i32
  %t9 = zext i8 %t6 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t8, %t9
  %t12 = icmp sle i32 %t8, %t10
  %t13 = and i1 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L4, label %L5  ; IF expression condition
L4:
  %t18 = load i8, ptr %item_s12338
  %t19 = zext i8 %t18 to i32
  %t20 = add i32 0, 32
  %t22 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t19, i32 %t20)
  %t23 = extractvalue {i32, i1} %t22, 0
  %t24 = extractvalue {i32, i1} %t22, 1
  br i1 %t24, label %L6, label %L7, !prof !0
L6:
  br label %L8
L8:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; arithmetic overflow
  unreachable
L7:
  %t26 = icmp slt i32 %t23, 0
  br i1 %t26, label %L11, label %L9, !prof !0
L9:
  %t27 = icmp sgt i32 %t23, 255
  br i1 %t27, label %L11, label %L10, !prof !0
L11:
  br label %L8  ; 'VAL
L10:
  %t28 = trunc i32 %t23 to i8
  br label %L12
L12:
  br label %L3
L5:
  %t29 = load i8, ptr %item_s12338
  br label %L13
L13:
  br label %L3
L3:
  %t30 = phi i8 [ %t28, %L12 ], [ %t29, %L13 ]
  %t33 = zext i8 %t30 to i32
  %t34 = icmp sge i32 %t33, 0
  %t35 = icmp sle i32 %t33, 255
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L15, label %L14, !prof !1
L14:
  br label %L8  ; bound check
L15:
  ret i8 %t30
}


; ============================================================
; PROCEDURE Trim
  ; [sparrow-http-compression.adb:13:4]
; ============================================================
define void @sparrow__http__compression__trim_s3701258035({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2) {
entry:
  %text_s12340 = alloca {ptr, ptr}
  %t34 = alloca i1  ; membership choices
  %t93 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %text_s12340
  %first_s12341 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %last_s12342 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-compression.adb:16:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L18
  ; -- loop header (L18)
L18:
  ; -- WHILE condition
  %t6 = load i32, ptr %first_s12341, !range !7
  %t7 = load i32, ptr %last_s12342, !range !8
  %t8 = icmp sle i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br label %Landthen_check23
Landthen_check23:
  br i1 %t10, label %Landthen_right21, label %Landthen_done22
Landthen_right21:
  ; apply Text (symbol)
  %t11 = load {ptr, ptr}, ptr %text_s12340
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = load i32, ptr %first_s12341, !range !7
  %a.last = sext i32 %t18 to i64
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t20  ; index - first
  %t23 = sub i64 %t21, %t20
  %t24 = add i64 %t23, 1
  %t25 = icmp slt i64 %t24, 1
  %index.room = select i1 %t25, i64 0, i64 %t24  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L24, label %L25, !prof !0
L24:
  br label %L26
L26:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; index check failed
  unreachable
L25:
  %t29 = sext i32 %t18 to i64
  %t30 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t29, %t30  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t34
  %t35 = add i8 0, 32
  %t36 = icmp eq i8 %a.elt, %t35
  %t37 = xor i1 %t36, 1
  %t38 = load i1, ptr %t34
  %t39 = and i1 %t38, %t37
  store i1 %t39, ptr %t34
  %t40 = load i1, ptr %t34
  br i1 %t40, label %L28, label %L27  ; try the next choice while none has matched
L28:
  %t42 = icmp eq i8 %a.elt, 9
  %t43 = xor i1 %t42, 1
  %t44 = load i1, ptr %t34
  %t45 = and i1 %t44, %t43
  store i1 %t45, ptr %t34
  br label %L27
L27:
  %t46 = load i1, ptr %t34
  %t47 = xor i1 %t46, 1
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge29
Landthen_merge29:
  br label %Landthen_done22
Landthen_done22:
  %t50 = phi i1 [ false, %Landthen_check23 ], [ %t49, %Landthen_merge29 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L19, label %L20  ; WHILE cond -> body/exit
  ; -- loop body (L19)
L19:
  ; [sparrow-http-compression.adb:17:10]
  ; ASSIGN First :=
  %t53 = load i32, ptr %first_s12341, !range !7
  %t54 = add i32 0, 1
  %t56 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t53, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L30, label %L31, !prof !0
L30:
  br label %L26  ; arithmetic overflow
L31:
  %t62 = icmp sge i32 %t57, 1
  %t63 = icmp sle i32 %t57, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L33, label %L32, !prof !1
L32:
  br label %L26  ; bound check
L33:
  store i32 %t57, ptr %first_s12341  ; assignment
  ; -- back to loop header
  br label %L18
  ; -- END LOOP (L20)
L20:
  ; [sparrow-http-compression.adb:19:7]
  ; LOOP (anonymous)
  %iteration.mark.65 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L34
  ; -- loop header (L34)
L34:
  ; -- WHILE condition
  %t66 = load i32, ptr %last_s12342, !range !8
  %t67 = load i32, ptr %first_s12341, !range !7
  %t68 = icmp sge i32 %t66, %t67
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br label %Landthen_check39
Landthen_check39:
  br i1 %t70, label %Landthen_right37, label %Landthen_done38
Landthen_right37:
  ; apply Text (symbol)
  %t71 = load {ptr, ptr}, ptr %text_s12340
  %a.data.72 = extractvalue {ptr, ptr} %t71, 0
  %a.bounds.73 = extractvalue {ptr, ptr} %t71, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t78 = load i32, ptr %last_s12342, !range !8
  %a.last.79 = sext i32 %t78 to i64
  %t80 = sext i32 %a1.first.75 to i64
  %t81 = sext i32 %a1.last.77 to i64
  %index.offset.82 = sub i64 %a.last.79, %t80  ; index - first
  %t83 = sub i64 %t81, %t80
  %t84 = add i64 %t83, 1
  %t85 = icmp slt i64 %t84, 1
  %index.room.86 = select i1 %t85, i64 0, i64 %t84  ; the elements
  %index.outside.87 = icmp uge i64 %index.offset.82, %index.room.86
  br i1 %index.outside.87, label %L40, label %L41, !prof !0
L40:
  br label %L26  ; index check failed
L41:
  %t88 = sext i32 %t78 to i64
  %t89 = sext i32 %a1.first.75 to i64
  %elt.offset.90 = sub nsw i64 %t88, %t89  ; index - A'FIRST
  %a.elt.addr.91 = getelementptr inbounds i8, ptr %a.data.72, i64 %elt.offset.90  ; &A (I)
  %a.elt.92 = load i8, ptr %a.elt.addr.91  ; A (I)
  store i1 true, ptr %t93
  %t94 = add i8 0, 32
  %t95 = icmp eq i8 %a.elt.92, %t94
  %t96 = xor i1 %t95, 1
  %t97 = load i1, ptr %t93
  %t98 = and i1 %t97, %t96
  store i1 %t98, ptr %t93
  %t99 = load i1, ptr %t93
  br i1 %t99, label %L43, label %L42  ; try the next choice while none has matched
L43:
  %t101 = icmp eq i8 %a.elt.92, 9
  %t102 = xor i1 %t101, 1
  %t103 = load i1, ptr %t93
  %t104 = and i1 %t103, %t102
  store i1 %t104, ptr %t93
  br label %L42
L42:
  %t105 = load i1, ptr %t93
  %t106 = xor i1 %t105, 1
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Landthen_merge44
Landthen_merge44:
  br label %Landthen_done38
Landthen_done38:
  %t109 = phi i1 [ false, %Landthen_check39 ], [ %t108, %Landthen_merge44 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L35, label %L36  ; WHILE cond -> body/exit
  ; -- loop body (L35)
L35:
  ; [sparrow-http-compression.adb:20:10]
  ; ASSIGN Last :=
  %t112 = load i32, ptr %last_s12342, !range !8
  %t113 = add i32 0, 1
  %t115 = sub nsw i32 %t112, %t113  ; wrapping here is erroneous or impossible
  %t119 = icmp sge i32 %t115, 0
  %t120 = icmp sle i32 %t115, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L46, label %L45, !prof !1
L45:
  br label %L26  ; bound check
L46:
  store i32 %t115, ptr %last_s12342  ; assignment
  ; -- back to loop header
  br label %L34
  ; -- END LOOP (L36)
L36:
  ret void
}


; ============================================================
; FUNCTION Is_Zero
  ; [sparrow-http-compression.adb:25:4]
; ============================================================
define i8 @sparrow__http__compression__is_zero_s3862502820({ptr, ptr} %p0) inlinehint {
entry:
  %text_s12344 = alloca {ptr, ptr}
  %t127 = alloca i8
  %index_s12384 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s12344
  ; [sparrow-http-compression.adb:27:7]
  ; RETURN from Is_Zero
  %t6 = load {ptr, ptr}, ptr %text_s12344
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
  %t18 = add i32 0, 1
  %t19 = add i32 0, 5
  %t20 = sext i32 %t18 to i64
  %t21 = sext i32 %t19 to i64
  %t22 = icmp sge i64 %t17, %t20
  %t23 = icmp sle i64 %t17, %t21
  %t24 = and i1 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check51
Landthen_check51:
  br i1 %t26, label %Landthen_right49, label %Landthen_done50
Landthen_right49:
  %t28 = load {ptr, ptr}, ptr %text_s12344
  %a.bounds.29 = extractvalue {ptr, ptr} %t28, 1
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %t32 = add i32 0, 2147483647  ; Last'LAST
  %t33 = icmp slt i32 %a1.last.31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Landthen_merge52
Landthen_merge52:
  br label %Landthen_done50
Landthen_done50:
  %t36 = phi i1 [ false, %Landthen_check51 ], [ %t35, %Landthen_merge52 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_check55
Landthen_check55:
  br i1 %t38, label %Landthen_right53, label %Landthen_done54
Landthen_right53:
  ; apply Text (symbol)
  %t39 = load {ptr, ptr}, ptr %text_s12344
  %a.data = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t47 = load {ptr, ptr}, ptr %text_s12344
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a.last = sext i32 %a1.first.50 to i64
  %t52 = sext i32 %a1.first.43 to i64
  %t53 = sext i32 %a1.last.45 to i64
  %index.offset = sub i64 %a.last, %t52  ; index - first
  %t55 = sub i64 %t53, %t52
  %t56 = add i64 %t55, 1
  %t57 = icmp slt i64 %t56, 1
  %index.room = select i1 %t57, i64 0, i64 %t56  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L56, label %L57, !prof !0
L56:
  br label %L58
L58:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t60)  ; index check failed
  unreachable
L57:
  %t61 = sext i32 %a1.first.50 to i64
  %t62 = sext i32 %a1.first.43 to i64
  %elt.offset = sub nsw i64 %t61, %t62  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t66 = add i8 0, 48
  %t67 = icmp eq i8 %a.elt, %t66
  %t68 = zext i1 %t67 to i8
  %t69 = icmp ne i8 %t68, 0
  br label %Landthen_merge59
Landthen_merge59:
  br label %Landthen_done54
Landthen_done54:
  %t70 = phi i1 [ false, %Landthen_check55 ], [ %t69, %Landthen_merge59 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Landthen_check62
Landthen_check62:
  br i1 %t72, label %Landthen_right60, label %Landthen_done61
Landthen_right60:
  %t74 = load {ptr, ptr}, ptr %text_s12344
  %a.bounds.75 = extractvalue {ptr, ptr} %t74, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = sext i32 %a1.first.77 to i64
  %t81 = sext i32 %a1.last.79 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %t86 = add i32 0, 1
  %t88 = sext i32 %t86 to i64
  %t87 = icmp eq i64 %t85, %t88
  %t89 = zext i1 %t87 to i8
  %t90 = icmp ne i8 %t89, 0
  br label %Lorelse_check65
Lorelse_check65:
  br i1 %t90, label %Lorelse_done64, label %Lorelse_right63
Lorelse_right63:
  ; apply Text (symbol)
  %t91 = load {ptr, ptr}, ptr %text_s12344
  %a.data.92 = extractvalue {ptr, ptr} %t91, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t99 = load {ptr, ptr}, ptr %text_s12344
  %a.bounds.100 = extractvalue {ptr, ptr} %t99, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %t103 = add i32 0, 1
  %t105 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.102, i32 %t103)
  %t106 = extractvalue {i32, i1} %t105, 0
  %t107 = extractvalue {i32, i1} %t105, 1
  br i1 %t107, label %L66, label %L67, !prof !0
L66:
  br label %L58  ; arithmetic overflow
L67:
  %a.last.108 = sext i32 %t106 to i64
  %t109 = sext i32 %a1.first.95 to i64
  %t110 = sext i32 %a1.last.97 to i64
  %index.offset.111 = sub i64 %a.last.108, %t109  ; index - first
  %t112 = sub i64 %t110, %t109
  %t113 = add i64 %t112, 1
  %t114 = icmp slt i64 %t113, 1
  %index.room.115 = select i1 %t114, i64 0, i64 %t113  ; the elements
  %index.outside.116 = icmp uge i64 %index.offset.111, %index.room.115
  br i1 %index.outside.116, label %L68, label %L69, !prof !0
L68:
  br label %L58  ; index check failed
L69:
  %t117 = sext i32 %t106 to i64
  %t118 = sext i32 %a1.first.95 to i64
  %elt.offset.119 = sub nsw i64 %t117, %t118  ; index - A'FIRST
  %a.elt.addr.120 = getelementptr inbounds i8, ptr %a.data.92, i64 %elt.offset.119  ; &A (I)
  %a.elt.121 = load i8, ptr %a.elt.addr.120  ; A (I)
  %t122 = add i8 0, 46
  %t123 = icmp eq i8 %a.elt.121, %t122
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br label %Landthen_check72
Landthen_check72:
  br i1 %t125, label %Landthen_right70, label %Landthen_done71
Landthen_right70:
  ; [sparrow-http-compression.adb:29:36]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t127
  ; [sparrow-http-compression.adb:29:36]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t129 = load {ptr, ptr}, ptr %text_s12344
  %a.bounds.130 = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %t133 = add i32 0, 2
  %t135 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.132, i32 %t133)
  %t136 = extractvalue {i32, i1} %t135, 0
  %t137 = extractvalue {i32, i1} %t135, 1
  br i1 %t137, label %L75, label %L76, !prof !0
L75:
  br label %L58  ; arithmetic overflow
L76:
  %t139 = load {ptr, ptr}, ptr %text_s12344
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.142 = load i32, ptr %a1.last.addr.141
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t136, %a1.last.142
  br i1 %Index.range.null, label %L80, label %L77, !prof !5  ; -> loop.exit / loop.init
L77:
  store i32 %t136, ptr %index_s12384
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L78
L78:
  %t145 = load i32, ptr %index_s12384
  ; -- the predicate, for this value of the loop parameter
  ; apply Text (symbol)
  %t146 = load {ptr, ptr}, ptr %text_s12344
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %a.bounds.148 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t153 = load i32, ptr %index_s12384, !range !7
  %a.last.154 = sext i32 %t153 to i64
  %t155 = sext i32 %a1.first.150 to i64
  %t156 = sext i32 %a1.last.152 to i64
  %index.offset.157 = sub i64 %a.last.154, %t155  ; index - first
  %t158 = sub i64 %t156, %t155
  %t159 = add i64 %t158, 1
  %t160 = icmp slt i64 %t159, 1
  %index.room.161 = select i1 %t160, i64 0, i64 %t159  ; the elements
  %index.outside.162 = icmp uge i64 %index.offset.157, %index.room.161
  br i1 %index.outside.162, label %L81, label %L82, !prof !0
L81:
  br label %L58  ; index check failed
L82:
  %t163 = sext i32 %t153 to i64
  %t164 = sext i32 %a1.first.150 to i64
  %elt.offset.165 = sub nsw i64 %t163, %t164  ; index - A'FIRST
  %a.elt.addr.166 = getelementptr inbounds i8, ptr %a.data.147, i64 %elt.offset.165  ; &A (I)
  %a.elt.167 = load i8, ptr %a.elt.addr.166  ; A (I)
  %t168 = add i8 0, 48
  %t169 = icmp eq i8 %a.elt.167, %t168
  %t170 = zext i1 %t169 to i8
  %t171 = icmp ne i8 %t170, 0
  br i1 %t171, label %L83, label %L84  ; the predicate decides / the domain goes on
L84:
  br label %L74
L83:
  br label %L79
L79:
  %Index.at.last = icmp eq i32 %t145, %a1.last.142
  br i1 %Index.at.last, label %L80, label %L85  ; -> loop.exit / loop.inc
L85:
  %t173 = add nsw i32 %t145, 1
  store i32 %t173, ptr %index_s12384
  br label %L78
L80:
  br label %L73
  ; -- the predicate decided the value before the domain ran out
L74:
  store i8 0, ptr %t127
  br label %L73
L73:
  %t174 = load i8, ptr %t127
  %t175 = icmp ne i8 %t174, 0
  br label %Landthen_merge86
Landthen_merge86:
  br label %Landthen_done71
Landthen_done71:
  %t176 = phi i1 [ false, %Landthen_check72 ], [ %t175, %Landthen_merge86 ]
  %t177 = zext i1 %t176 to i8
  %t178 = icmp ne i8 %t177, 0
  br label %Lorelse_merge87
Lorelse_merge87:
  br label %Lorelse_done64
Lorelse_done64:
  %t179 = phi i1 [ true, %Lorelse_check65 ], [ %t178, %Lorelse_merge87 ]
  %t180 = zext i1 %t179 to i8
  %t181 = icmp ne i8 %t180, 0
  br label %Landthen_merge88
Landthen_merge88:
  br label %Landthen_done61
Landthen_done61:
  %t182 = phi i1 [ false, %Landthen_check62 ], [ %t181, %Landthen_merge88 ]
  %t183 = zext i1 %t182 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t183
}


; ============================================================
; FUNCTION Accepts_Gzip
  ; [sparrow-http-compression.adb:31:4]
; ============================================================
define i8 @sparrow__http__compression__accepts_gzip_s3862502820({ptr, ptr} %p0) {
entry:
  %accept_encoding_s12346 = alloca {ptr, ptr}
  %gzip_weight_s12347 = alloca i32
  %any_weight_s12348 = alloca i32
  %start_s12349 = alloca i32
  %stop_s12350 = alloca i32
  %semicolon_s12351 = alloca i32
  %index_s12352 = alloca i32  ; loop parameter
  %index_s12353 = alloca i32  ; loop parameter
  %name_first_s12354 = alloca i32
  %name_last_s12355 = alloca i32
  %weight_s12356 = alloca i32
  %t159 = alloca i32  ; copy-in/copy-out temp
  %t162 = alloca i32  ; copy-in/copy-out temp
  %item_first_s12357 = alloca i32
  %item_last_s12358 = alloca i32
  %t195 = alloca i32  ; copy-in/copy-out temp
  %t198 = alloca i32  ; copy-in/copy-out temp
  %value_first_s12359 = alloca i32
  %value_last_s12360 = alloca i32
  %t265 = alloca i32  ; copy-in/copy-out temp
  %t268 = alloca i32  ; copy-in/copy-out temp
  %t330 = alloca i32  ; copy-in/copy-out temp
  %t333 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %name_s12361 = alloca {ptr, ptr}
  %a.bounds.slot.409 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.432 = alloca [2 x i32]  ; bounds for 1 dims
  %t486 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L90, label %L89, !prof !1  ; stack extent probe
L89:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L90
L90:
  store {ptr, ptr} %p0, ptr %accept_encoding_s12346
  ; [sparrow-http-compression.adb:32:7]
  ; VAR Gzip_Weight : i32
  %t5 = add i32 0, 1
  %t8 = sub nsw i32 0, %t5  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t8, ptr %gzip_weight_s12347
  ; [sparrow-http-compression.adb:33:7]
  ; VAR Any_Weight : i32
  %t9 = add i32 0, 1
  %t12 = sub nsw i32 0, %t9  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t12, ptr %any_weight_s12348
  ; [sparrow-http-compression.adb:34:7]
  ; VAR Start : i32
  ; [sparrow-http-compression.adb:36:7]
  ; IF statement
  ; -- evaluate condition
  %t14 = load {ptr, ptr}, ptr %accept_encoding_s12346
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
  %t26 = add i32 0, 0
  %t28 = sext i32 %t26 to i64
  %t27 = icmp eq i64 %t25, %t28
  %t29 = zext i1 %t27 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Lorelse_check94
Lorelse_check94:
  br i1 %t30, label %Lorelse_done93, label %Lorelse_right92
Lorelse_right92:
  %t32 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.bounds.33 = extractvalue {ptr, ptr} %t32, 1
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t36 = add i32 0, 2147483647  ; Last'LAST
  %t37 = icmp eq i32 %a1.last.35, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Lorelse_merge95
Lorelse_merge95:
  br label %Lorelse_done93
Lorelse_done93:
  %t40 = phi i1 [ true, %Lorelse_check94 ], [ %t39, %Lorelse_merge95 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L96, label %L97  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L96:
  ; [sparrow-http-compression.adb:37:10]
  ; RETURN from Accepts_Gzip
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L97:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-http-compression.adb:39:7]
  ; ASSIGN Start :=
  %t45 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.bounds.46 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  store i32 %a1.first.48, ptr %start_s12349  ; assignment
  ; [sparrow-http-compression.adb:40:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L98
  ; -- loop header (L98)
L98:
  ; -- WHILE condition
  %t51 = load i32, ptr %start_s12349, !range !7
  %t53 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.bounds.54 = extractvalue {ptr, ptr} %t53, 1
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %t57 = icmp sle i32 %t51, %a1.last.56
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L99, label %L100  ; WHILE cond -> body/exit
  ; -- loop body (L99)
L99:
  ; [sparrow-http-compression.adb:41:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-compression.adb:42:13]
  ; VAR Stop : i32
  %t61 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.bounds.62 = extractvalue {ptr, ptr} %t61, 1
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  store i32 %a1.last.64, ptr %stop_s12350
  ; [sparrow-http-compression.adb:43:13]
  ; VAR Semicolon : i32
  %t65 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t65, ptr %semicolon_s12351
  ; [sparrow-http-compression.adb:45:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t66 = load i32, ptr %start_s12349, !range !7
  %t68 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t66, %a1.last.71
  br i1 %Index.range.null, label %L104, label %L101, !prof !5  ; -> loop.exit / loop.init
L101:
  store i32 %t66, ptr %index_s12352
  %iteration.mark.73 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
L102:
  %t74 = load i32, ptr %index_s12352
  ; [sparrow-http-compression.adb:46:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Accept_Encoding (symbol)
  %t75 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.data = extractvalue {ptr, ptr} %t75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = load i32, ptr %index_s12352, !range !7
  %a.last = sext i32 %t82 to i64
  %t84 = sext i32 %a1.first.79 to i64
  %t85 = sext i32 %a1.last.81 to i64
  %index.offset = sub i64 %a.last, %t84  ; index - first
  %t87 = sub i64 %t85, %t84
  %t88 = add i64 %t87, 1
  %t89 = icmp slt i64 %t88, 1
  %index.room = select i1 %t89, i64 0, i64 %t88  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L106, label %L107, !prof !0
L106:
  br label %L108
L108:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t92)  ; index check failed
  unreachable
L107:
  %t93 = sext i32 %t82 to i64
  %t94 = sext i32 %a1.first.79 to i64
  %elt.offset = sub nsw i64 %t93, %t94  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t98 = add i8 0, 44
  %t99 = icmp eq i8 %a.elt, %t98
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br i1 %t101, label %L109, label %L110  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L109:
  ; [sparrow-http-compression.adb:47:19]
  ; ASSIGN Stop :=
  %t102 = load i32, ptr %index_s12352, !range !7
  %t103 = add i32 0, 1
  %t105 = sub nsw i32 %t102, %t103  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t105, ptr %stop_s12350  ; assignment
  ; [sparrow-http-compression.adb:48:19]
  ; EXIT (innermost loop)
  br label %L104  ; unconditional exit
L110:
  br label %L105
  ; -- END IF
L105:
  br label %L103
L103:
  %Index.at.last = icmp eq i32 %t74, %a1.last.71
  br i1 %Index.at.last, label %L104, label %L111  ; -> loop.exit / loop.inc
L111:
  %t108 = add nsw i32 %t74, 1
  store i32 %t108, ptr %index_s12352
  br label %L102
L104:
  ; [sparrow-http-compression.adb:51:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t109 = load i32, ptr %start_s12349, !range !7
  %t110 = load i32, ptr %stop_s12350, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.111 = icmp sgt i32 %t109, %t110
  br i1 %Index.range.null.111, label %L115, label %L112, !prof !5  ; -> loop.exit / loop.init
L112:
  store i32 %t109, ptr %index_s12353
  %iteration.mark.112 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L113
L113:
  %t113 = load i32, ptr %index_s12353
  ; [sparrow-http-compression.adb:52:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Accept_Encoding (symbol)
  %t114 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.data.115 = extractvalue {ptr, ptr} %t114, 0
  %a.bounds.116 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t121 = load i32, ptr %index_s12353, !range !7
  %a.last.122 = sext i32 %t121 to i64
  %t123 = sext i32 %a1.first.118 to i64
  %t124 = sext i32 %a1.last.120 to i64
  %index.offset.125 = sub i64 %a.last.122, %t123  ; index - first
  %t126 = sub i64 %t124, %t123
  %t127 = add i64 %t126, 1
  %t128 = icmp slt i64 %t127, 1
  %index.room.129 = select i1 %t128, i64 0, i64 %t127  ; the elements
  %index.outside.130 = icmp uge i64 %index.offset.125, %index.room.129
  br i1 %index.outside.130, label %L117, label %L118, !prof !0
L117:
  br label %L108  ; index check failed
L118:
  %t131 = sext i32 %t121 to i64
  %t132 = sext i32 %a1.first.118 to i64
  %elt.offset.133 = sub nsw i64 %t131, %t132  ; index - A'FIRST
  %a.elt.addr.134 = getelementptr inbounds i8, ptr %a.data.115, i64 %elt.offset.133  ; &A (I)
  %a.elt.135 = load i8, ptr %a.elt.addr.134  ; A (I)
  %t136 = add i8 0, 59
  %t137 = icmp eq i8 %a.elt.135, %t136
  %t138 = zext i1 %t137 to i8
  %t139 = icmp ne i8 %t138, 0
  br i1 %t139, label %L119, label %L120  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L119:
  ; [sparrow-http-compression.adb:53:19]
  ; ASSIGN Semicolon :=
  %t140 = load i32, ptr %index_s12353, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t140, ptr %semicolon_s12351  ; assignment
  ; [sparrow-http-compression.adb:54:19]
  ; EXIT (innermost loop)
  br label %L115  ; unconditional exit
L120:
  br label %L116
  ; -- END IF
L116:
  br label %L114
L114:
  %Index.at.last.142 = icmp eq i32 %t113, %t110
  br i1 %Index.at.last.142, label %L115, label %L121  ; -> loop.exit / loop.inc
L121:
  %t143 = add nsw i32 %t113, 1
  store i32 %t143, ptr %index_s12353
  br label %L113
L115:
  ; [sparrow-http-compression.adb:57:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-compression.adb:58:16]
  ; VAR Name_First : i32
  %t144 = load i32, ptr %start_s12349, !range !7
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t144, ptr %name_first_s12354
  ; [sparrow-http-compression.adb:59:16]
  ; VAR Name_Last : i32
  ; [sparrow-http-compression.adb:59:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t145 = load i32, ptr %semicolon_s12351, !range !8
  %t146 = add i32 0, 0
  %t147 = icmp sgt i32 %t145, %t146
  %t148 = zext i1 %t147 to i8
  %t149 = icmp ne i8 %t148, 0
  br i1 %t149, label %L123, label %L124  ; IF expression condition
L123:
  %t150 = load i32, ptr %semicolon_s12351, !range !8
  %t151 = add i32 0, 1
  %t153 = sub nsw i32 %t150, %t151  ; wrapping here is erroneous or impossible
  br label %L125
L125:
  br label %L122
L124:
  %t154 = load i32, ptr %stop_s12350, !range !8
  br label %L126
L126:
  br label %L122
L122:
  %t155 = phi i32 [ %t153, %L125 ], [ %t154, %L126 ]
  store i32 %t155, ptr %name_last_s12355
  ; [sparrow-http-compression.adb:60:16]
  ; VAR Weight : i32
  %t156 = add i32 0, 1
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t156, ptr %weight_s12356
  ; [sparrow-http-compression.adb:62:16]
  ; CALL Trim
  ; apply Trim (procedure)
  %t157 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %t160 = load i32, ptr %name_first_s12354
  store i32 %t160, ptr %t159  ; copy-in
  %t163 = load i32, ptr %name_last_s12355
  store i32 %t163, ptr %t162  ; copy-in
  call void @sparrow__http__compression__trim_s3701258035({ptr, ptr} %t157, ptr %t159, ptr %t162)
  %t164 = load i32, ptr %t159  ; copy-out
  %t167 = icmp sge i32 %t164, 1
  %t168 = icmp sle i32 %t164, 2147483647
  %t169 = and i1 %t167, %t168
  br i1 %t169, label %L128, label %L127, !prof !1
L127:
  br label %L108  ; bound check
L128:
  store i32 %t164, ptr %name_first_s12354  ; OUT param copy-back
  %t170 = load i32, ptr %t162  ; copy-out
  %t173 = icmp sge i32 %t170, 0
  %t174 = icmp sle i32 %t170, 2147483647
  %t175 = and i1 %t173, %t174
  br i1 %t175, label %L130, label %L129, !prof !1
L129:
  br label %L108  ; bound check
L130:
  store i32 %t170, ptr %name_last_s12355  ; OUT param copy-back
  ; [sparrow-http-compression.adb:64:16]
  ; IF statement
  ; -- evaluate condition
  %t176 = load i32, ptr %semicolon_s12351, !range !8
  %t177 = add i32 0, 0
  %t178 = icmp sgt i32 %t176, %t177
  %t179 = zext i1 %t178 to i8
  %t180 = icmp ne i8 %t179, 0
  br i1 %t180, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-http-compression.adb:65:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-compression.adb:66:22]
  ; VAR Item_First : i32
  %t181 = load i32, ptr %semicolon_s12351, !range !8
  %t182 = add i32 0, 1
  %t184 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t181, i32 %t182)
  %t185 = extractvalue {i32, i1} %t184, 0
  %t186 = extractvalue {i32, i1} %t184, 1
  br i1 %t186, label %L134, label %L135, !prof !0
L134:
  br label %L108  ; arithmetic overflow
L135:
  %t189 = icmp sge i32 %t185, 1
  %t190 = icmp sle i32 %t185, 2147483647
  %t191 = and i1 %t189, %t190
  br i1 %t191, label %L137, label %L136, !prof !1
L136:
  br label %L108  ; bound check
L137:
  store i32 %t185, ptr %item_first_s12357
  ; [sparrow-http-compression.adb:67:22]
  ; VAR Item_Last : i32
  %t192 = load i32, ptr %stop_s12350, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t192, ptr %item_last_s12358
  ; [sparrow-http-compression.adb:69:22]
  ; CALL Trim
  ; apply Trim (procedure)
  %t193 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %t196 = load i32, ptr %item_first_s12357
  store i32 %t196, ptr %t195  ; copy-in
  %t199 = load i32, ptr %item_last_s12358
  store i32 %t199, ptr %t198  ; copy-in
  call void @sparrow__http__compression__trim_s3701258035({ptr, ptr} %t193, ptr %t195, ptr %t198)
  %t200 = load i32, ptr %t195  ; copy-out
  %t203 = icmp sge i32 %t200, 1
  %t204 = icmp sle i32 %t200, 2147483647
  %t205 = and i1 %t203, %t204
  br i1 %t205, label %L139, label %L138, !prof !1
L138:
  br label %L108  ; bound check
L139:
  store i32 %t200, ptr %item_first_s12357  ; OUT param copy-back
  %t206 = load i32, ptr %t198  ; copy-out
  %t209 = icmp sge i32 %t206, 0
  %t210 = icmp sle i32 %t206, 2147483647
  %t211 = and i1 %t209, %t210
  br i1 %t211, label %L141, label %L140, !prof !1
L140:
  br label %L108  ; bound check
L141:
  store i32 %t206, ptr %item_last_s12358  ; OUT param copy-back
  ; [sparrow-http-compression.adb:70:22]
  ; IF statement
  ; -- evaluate condition
  %t212 = load i32, ptr %item_last_s12358
  %t213 = load i32, ptr %item_first_s12357
  %t215 = sub nsw i32 %t212, %t213  ; wrapping here is erroneous or impossible
  %t216 = add i32 0, 1
  %t217 = icmp sge i32 %t215, %t216
  %t218 = zext i1 %t217 to i8
  %t219 = icmp ne i8 %t218, 0
  br label %Landthen_check145
Landthen_check145:
  br i1 %t219, label %Landthen_right143, label %Landthen_done144
Landthen_right143:
  ; apply Lower (function)
  ; apply Accept_Encoding (symbol)
  %t220 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.data.221 = extractvalue {ptr, ptr} %t220, 0
  %a.bounds.222 = extractvalue {ptr, ptr} %t220, 1
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  %a1.first.224 = load i32, ptr %a1.first.addr.223
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.222, i32 1
  %a1.last.226 = load i32, ptr %a1.last.addr.225
  %t227 = load i32, ptr %item_first_s12357
  %a.last.228 = sext i32 %t227 to i64
  %t229 = sext i32 %a1.first.224 to i64
  %t230 = sext i32 %a1.last.226 to i64
  %index.offset.231 = sub i64 %a.last.228, %t229  ; index - first
  %t232 = sub i64 %t230, %t229
  %t233 = add i64 %t232, 1
  %t234 = icmp slt i64 %t233, 1
  %index.room.235 = select i1 %t234, i64 0, i64 %t233  ; the elements
  %index.outside.236 = icmp uge i64 %index.offset.231, %index.room.235
  br i1 %index.outside.236, label %L146, label %L147, !prof !0
L146:
  br label %L108  ; index check failed
L147:
  %t237 = sext i32 %t227 to i64
  %t238 = sext i32 %a1.first.224 to i64
  %elt.offset.239 = sub nsw i64 %t237, %t238  ; index - A'FIRST
  %a.elt.addr.240 = getelementptr inbounds i8, ptr %a.data.221, i64 %elt.offset.239  ; &A (I)
  %a.elt.241 = load i8, ptr %a.elt.addr.240  ; A (I)
  %t244 = zext i8 %a.elt.241 to i32
  %t245 = icmp sge i32 %t244, 0
  %t246 = icmp sle i32 %t244, 255
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L149, label %L148, !prof !1
L148:
  br label %L108  ; bound check
L149:
  %t248 = call i8 @sparrow__http__compression__lower_s3252237061(i8 %a.elt.241)
  %t249 = add i8 0, 113
  %t250 = icmp eq i8 %t248, %t249
  %t251 = zext i1 %t250 to i8
  %t252 = icmp ne i8 %t251, 0
  br label %Landthen_merge150
Landthen_merge150:
  br label %Landthen_done144
Landthen_done144:
  %t253 = phi i1 [ false, %Landthen_check145 ], [ %t252, %Landthen_merge150 ]
  %t254 = zext i1 %t253 to i8
  %t255 = icmp ne i8 %t254, 0
  br i1 %t255, label %L151, label %L152  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L151:
  ; [sparrow-http-compression.adb:71:25]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-compression.adb:72:28]
  ; VAR Value_First : i32
  %t256 = load i32, ptr %item_first_s12357
  %t257 = add i32 0, 1
  %t259 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t256, i32 %t257)
  %t260 = extractvalue {i32, i1} %t259, 0
  %t261 = extractvalue {i32, i1} %t259, 1
  br i1 %t261, label %L153, label %L154, !prof !0
L153:
  br label %L108  ; arithmetic overflow
L154:
  store i32 %t260, ptr %value_first_s12359
  ; [sparrow-http-compression.adb:73:28]
  ; VAR Value_Last : i32
  %t262 = load i32, ptr %item_last_s12358
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t262, ptr %value_last_s12360
  ; [sparrow-http-compression.adb:75:28]
  ; CALL Trim
  ; apply Trim (procedure)
  %t263 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %t266 = load i32, ptr %value_first_s12359
  store i32 %t266, ptr %t265  ; copy-in
  %t269 = load i32, ptr %value_last_s12360
  store i32 %t269, ptr %t268  ; copy-in
  call void @sparrow__http__compression__trim_s3701258035({ptr, ptr} %t263, ptr %t265, ptr %t268)
  %t270 = load i32, ptr %t265  ; copy-out
  %t273 = icmp sge i32 %t270, 1
  %t274 = icmp sle i32 %t270, 2147483647
  %t275 = and i1 %t273, %t274
  br i1 %t275, label %L156, label %L155, !prof !1
L155:
  br label %L108  ; bound check
L156:
  store i32 %t270, ptr %value_first_s12359  ; OUT param copy-back
  %t276 = load i32, ptr %t268  ; copy-out
  %t279 = icmp sge i32 %t276, 0
  %t280 = icmp sle i32 %t276, 2147483647
  %t281 = and i1 %t279, %t280
  br i1 %t281, label %L158, label %L157, !prof !1
L157:
  br label %L108  ; bound check
L158:
  store i32 %t276, ptr %value_last_s12360  ; OUT param copy-back
  ; [sparrow-http-compression.adb:76:28]
  ; IF statement
  ; -- evaluate condition
  %t282 = load i32, ptr %value_first_s12359
  %t283 = load i32, ptr %value_last_s12360
  %t284 = icmp sle i32 %t282, %t283
  %t285 = zext i1 %t284 to i8
  %t286 = icmp ne i8 %t285, 0
  br label %Landthen_check162
Landthen_check162:
  br i1 %t286, label %Landthen_right160, label %Landthen_done161
Landthen_right160:
  ; apply Accept_Encoding (symbol)
  %t287 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.data.288 = extractvalue {ptr, ptr} %t287, 0
  %a.bounds.289 = extractvalue {ptr, ptr} %t287, 1
  %a1.first.addr.290 = getelementptr inbounds i32, ptr %a.bounds.289, i32 0
  %a1.first.291 = load i32, ptr %a1.first.addr.290
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.289, i32 1
  %a1.last.293 = load i32, ptr %a1.last.addr.292
  %t294 = load i32, ptr %value_first_s12359
  %a.last.295 = sext i32 %t294 to i64
  %t296 = sext i32 %a1.first.291 to i64
  %t297 = sext i32 %a1.last.293 to i64
  %index.offset.298 = sub i64 %a.last.295, %t296  ; index - first
  %t299 = sub i64 %t297, %t296
  %t300 = add i64 %t299, 1
  %t301 = icmp slt i64 %t300, 1
  %index.room.302 = select i1 %t301, i64 0, i64 %t300  ; the elements
  %index.outside.303 = icmp uge i64 %index.offset.298, %index.room.302
  br i1 %index.outside.303, label %L163, label %L164, !prof !0
L163:
  br label %L108  ; index check failed
L164:
  %t304 = sext i32 %t294 to i64
  %t305 = sext i32 %a1.first.291 to i64
  %elt.offset.306 = sub nsw i64 %t304, %t305  ; index - A'FIRST
  %a.elt.addr.307 = getelementptr inbounds i8, ptr %a.data.288, i64 %elt.offset.306  ; &A (I)
  %a.elt.308 = load i8, ptr %a.elt.addr.307  ; A (I)
  %t309 = add i8 0, 61
  %t310 = icmp eq i8 %a.elt.308, %t309
  %t311 = zext i1 %t310 to i8
  %t312 = icmp ne i8 %t311, 0
  br label %Landthen_merge165
Landthen_merge165:
  br label %Landthen_done161
Landthen_done161:
  %t313 = phi i1 [ false, %Landthen_check162 ], [ %t312, %Landthen_merge165 ]
  %t314 = zext i1 %t313 to i8
  %t315 = icmp ne i8 %t314, 0
  br i1 %t315, label %L166, label %L167  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L166:
  ; [sparrow-http-compression.adb:77:31]
  ; ASSIGN Value_First :=
  %t316 = load i32, ptr %value_first_s12359
  %t317 = add i32 0, 1
  %t319 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t316, i32 %t317)
  %t320 = extractvalue {i32, i1} %t319, 0
  %t321 = extractvalue {i32, i1} %t319, 1
  br i1 %t321, label %L168, label %L169, !prof !0
L168:
  br label %L108  ; arithmetic overflow
L169:
  %t325 = icmp sge i32 %t320, 1
  %t326 = icmp sle i32 %t320, 2147483647
  %t327 = and i1 %t325, %t326
  br i1 %t327, label %L171, label %L170, !prof !1
L170:
  br label %L108  ; bound check
L171:
  store i32 %t320, ptr %value_first_s12359  ; assignment
  ; [sparrow-http-compression.adb:78:31]
  ; CALL Trim
  ; apply Trim (procedure)
  %t328 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %t331 = load i32, ptr %value_first_s12359
  store i32 %t331, ptr %t330  ; copy-in
  %t334 = load i32, ptr %value_last_s12360
  store i32 %t334, ptr %t333  ; copy-in
  call void @sparrow__http__compression__trim_s3701258035({ptr, ptr} %t328, ptr %t330, ptr %t333)
  %t335 = load i32, ptr %t330  ; copy-out
  %t338 = icmp sge i32 %t335, 1
  %t339 = icmp sle i32 %t335, 2147483647
  %t340 = and i1 %t338, %t339
  br i1 %t340, label %L173, label %L172, !prof !1
L172:
  br label %L108  ; bound check
L173:
  store i32 %t335, ptr %value_first_s12359  ; OUT param copy-back
  %t341 = load i32, ptr %t333  ; copy-out
  %t344 = icmp sge i32 %t341, 0
  %t345 = icmp sle i32 %t341, 2147483647
  %t346 = and i1 %t344, %t345
  br i1 %t346, label %L175, label %L174, !prof !1
L174:
  br label %L108  ; bound check
L175:
  store i32 %t341, ptr %value_last_s12360  ; OUT param copy-back
  ; [sparrow-http-compression.adb:79:31]
  ; IF statement
  ; -- evaluate condition
  %t347 = load i32, ptr %value_first_s12359
  %t348 = load i32, ptr %value_last_s12360
  %t349 = icmp sle i32 %t347, %t348
  %t350 = zext i1 %t349 to i8
  %t351 = icmp ne i8 %t350, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t351, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  ; apply Is_Zero (function)
  ; apply Accept_Encoding (symbol)
  %t352 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.data.353 = extractvalue {ptr, ptr} %t352, 0
  %a.bounds.354 = extractvalue {ptr, ptr} %t352, 1
  %a1.first.addr.355 = getelementptr inbounds i32, ptr %a.bounds.354, i32 0
  %a1.first.356 = load i32, ptr %a1.first.addr.355
  %a1.last.addr.357 = getelementptr inbounds i32, ptr %a.bounds.354, i32 1
  %a1.last.358 = load i32, ptr %a1.last.addr.357
  %t359 = load i32, ptr %value_first_s12359
  %t360 = load i32, ptr %value_last_s12360
  %t361 = icmp slt i32 %t359, %a1.first.356
  %t362 = icmp sgt i32 %t359, %a1.last.358
  %t363 = or i1 %t361, %t362
  %t364 = icmp slt i32 %t360, %a1.first.356
  %t365 = or i1 %t363, %t364
  %t366 = icmp sgt i32 %t360, %a1.last.358
  %t367 = or i1 %t365, %t366
  %t368 = icmp sle i32 %t359, %t360
  %t369 = and i1 %t367, %t368
  br i1 %t369, label %L180, label %L181, !prof !0
L180:
  br label %L108  ; slice bound outside array
L181:
  %t370 = sub i32 %t359, %a1.first.356
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.353, i32 %t370  ; &A (slice'FIRST)
  %a1.first.addr.373 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t359, ptr %a1.first.addr.373
  %a1.last.addr.374 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t360, ptr %a1.last.addr.374
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t377 = call i8 @sparrow__http__compression__is_zero_s3862502820({ptr, ptr} %fat)
  %t378 = icmp ne i8 %t377, 0
  br label %Landthen_merge182
Landthen_merge182:
  br label %Landthen_done178
Landthen_done178:
  %t379 = phi i1 [ false, %Landthen_check179 ], [ %t378, %Landthen_merge182 ]
  %t380 = zext i1 %t379 to i8
  %t381 = icmp ne i8 %t380, 0
  br i1 %t381, label %L183, label %L184  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L183:
  ; [sparrow-http-compression.adb:82:34]
  ; ASSIGN Weight :=
  %t382 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t382, ptr %weight_s12356  ; assignment
  br label %L176
L184:
  br label %L176
  ; -- END IF
L176:
  br label %L159
L167:
  br label %L159
  ; -- END IF
L159:
  br label %L142
L152:
  br label %L142
  ; -- END IF
L142:
  br label %L131
L133:
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-http-compression.adb:89:16]
  ; IF statement
  ; -- evaluate condition
  %t384 = load i32, ptr %name_first_s12354
  %t385 = load i32, ptr %name_last_s12355
  %t386 = icmp sle i32 %t384, %t385
  %t387 = zext i1 %t386 to i8
  %t388 = icmp ne i8 %t387, 0
  br i1 %t388, label %L186, label %L187  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L186:
  ; [sparrow-http-compression.adb:90:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-compression.adb:91:22]
  ; CONST Name : {ptr, ptr}
  ; apply Accept_Encoding (symbol)
  %t389 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.data.390 = extractvalue {ptr, ptr} %t389, 0
  %a.bounds.391 = extractvalue {ptr, ptr} %t389, 1
  %a1.first.addr.392 = getelementptr inbounds i32, ptr %a.bounds.391, i32 0
  %a1.first.393 = load i32, ptr %a1.first.addr.392
  %a1.last.addr.394 = getelementptr inbounds i32, ptr %a.bounds.391, i32 1
  %a1.last.395 = load i32, ptr %a1.last.addr.394
  %t396 = load i32, ptr %name_first_s12354
  %t397 = load i32, ptr %name_last_s12355
  %t398 = icmp slt i32 %t396, %a1.first.393
  %t399 = icmp sgt i32 %t396, %a1.last.395
  %t400 = or i1 %t398, %t399
  %t401 = icmp slt i32 %t397, %a1.first.393
  %t402 = or i1 %t400, %t401
  %t403 = icmp sgt i32 %t397, %a1.last.395
  %t404 = or i1 %t402, %t403
  %t405 = icmp sle i32 %t396, %t397
  %t406 = and i1 %t404, %t405
  br i1 %t406, label %L188, label %L189, !prof !0
L188:
  br label %L108  ; slice bound outside array
L189:
  %t407 = sub i32 %t396, %a1.first.393
  %slice.data.408 = getelementptr inbounds [1 x i8], ptr %a.data.390, i32 %t407  ; &A (slice'FIRST)
  %a1.first.addr.410 = getelementptr inbounds i32, ptr %a.bounds.slot.409, i32 0
  store i32 %t396, ptr %a1.first.addr.410
  %a1.last.addr.411 = getelementptr inbounds i32, ptr %a.bounds.slot.409, i32 1
  store i32 %t397, ptr %a1.last.addr.411
  %fat.data.412 = insertvalue {ptr, ptr} undef, ptr %slice.data.408, 0
  %fat.413 = insertvalue {ptr, ptr} %fat.data.412, ptr %a.bounds.slot.409, 1
  %a.data.414 = extractvalue {ptr, ptr} %fat.413, 0
  %a.bounds.415 = extractvalue {ptr, ptr} %fat.413, 1
  %a1.first.addr.416 = getelementptr inbounds i32, ptr %a.bounds.415, i32 0
  %a1.first.417 = load i32, ptr %a1.first.addr.416
  %a1.last.addr.418 = getelementptr inbounds i32, ptr %a.bounds.415, i32 1
  %a1.last.419 = load i32, ptr %a1.last.addr.418
  %t420 = sext i32 %a1.first.417 to i64
  %t421 = sext i32 %a1.last.419 to i64
  %t422 = sub i64 %t421, %t420
  %t423 = add i64 %t422, 1
  %t424 = icmp sgt i64 %t420, %t421
  %t425 = select i1 %t424, i64 0, i64 %t423
  %stack.now.426 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.427 = ptrtoint ptr %stack.now.426 to i64
  %frame.reaches = sub i64 %stack.now.addr.427, %t425  ; where this frame reaches
  %stack.floor.429 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.430 = icmp ugt i64 %frame.reaches, %stack.floor.429
  br i1 %stack.fits.430, label %L191, label %L190, !prof !1  ; stack extent probe
L190:
  call void @__ada_stack_check(i64 %t425)  ; storage exhaustion check
  br label %L191
L191:
  %t431 = alloca i8, i64 %t425, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t431)
  call void @llvm.memcpy.p0.p0.i64(ptr %t431, ptr %a.data.414, i64 %t425, i1 false)
  %a1.first.addr.433 = getelementptr inbounds i32, ptr %a.bounds.slot.432, i32 0
  store i32 %a1.first.417, ptr %a1.first.addr.433
  %a1.last.addr.434 = getelementptr inbounds i32, ptr %a.bounds.slot.432, i32 1
  store i32 %a1.last.419, ptr %a1.last.addr.434
  %fat.data.435 = insertvalue {ptr, ptr} undef, ptr %t431, 0
  %fat.436 = insertvalue {ptr, ptr} %fat.data.435, ptr %a.bounds.slot.432, 1
  store {ptr, ptr} %fat.436, ptr %name_s12361
  ; [sparrow-http-compression.adb:93:22]
  ; IF statement
  ; -- evaluate condition
  ; apply Equal_Ignoring_Case (function)
  %t437 = load {ptr, ptr}, ptr %name_s12361
  %t438 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.439 = insertvalue {ptr, ptr} undef, ptr %t438, 0
  %fat.440 = insertvalue {ptr, ptr} %fat.data.439, ptr @.bnd1, 1
  %t441 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t437, {ptr, ptr} %fat.440)
  %t442 = icmp ne i8 %t441, 0
  br label %Lorelse_check195
Lorelse_check195:
  br i1 %t442, label %Lorelse_done194, label %Lorelse_right193
Lorelse_right193:
  ; apply Equal_Ignoring_Case (function)
  %t443 = load {ptr, ptr}, ptr %name_s12361
  %t444 = getelementptr [6 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.445 = insertvalue {ptr, ptr} undef, ptr %t444, 0
  %fat.446 = insertvalue {ptr, ptr} %fat.data.445, ptr @.bnd2, 1
  %t447 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t443, {ptr, ptr} %fat.446)
  %t448 = icmp ne i8 %t447, 0
  br label %Lorelse_merge196
Lorelse_merge196:
  br label %Lorelse_done194
Lorelse_done194:
  %t449 = phi i1 [ true, %Lorelse_check195 ], [ %t448, %Lorelse_merge196 ]
  %t450 = zext i1 %t449 to i8
  %t451 = icmp ne i8 %t450, 0
  br i1 %t451, label %L197, label %L198  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L197:
  ; [sparrow-http-compression.adb:96:25]
  ; ASSIGN Gzip_Weight :=
  %t452 = load i32, ptr %weight_s12356
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t452, ptr %gzip_weight_s12347  ; assignment
  br label %L192

  ; -- ELSIF #1
  ; [sparrow-http-compression.adb:97:22]
L198:
  %t454 = load {ptr, ptr}, ptr %name_s12361
  %t455 = getelementptr [1 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.456 = insertvalue {ptr, ptr} undef, ptr %t455, 0
  %fat.457 = insertvalue {ptr, ptr} %fat.data.456, ptr @.bnd3, 1
  %a.bounds.458 = extractvalue {ptr, ptr} %t454, 1
  %a1.first.addr.459 = getelementptr inbounds i32, ptr %a.bounds.458, i32 0
  %a1.first.460 = load i32, ptr %a1.first.addr.459
  %a1.last.addr.461 = getelementptr inbounds i32, ptr %a.bounds.458, i32 1
  %a1.last.462 = load i32, ptr %a1.last.addr.461
  %t463 = sext i32 %a1.first.460 to i64
  %t464 = sext i32 %a1.last.462 to i64
  %t465 = sub i64 %t464, %t463
  %t466 = add i64 %t465, 1
  %t467 = icmp sgt i64 %t463, %t464
  %t468 = select i1 %t467, i64 0, i64 %t466
  %a.bounds.469 = extractvalue {ptr, ptr} %fat.457, 1
  %a1.first.addr.470 = getelementptr inbounds i32, ptr %a.bounds.469, i32 0
  %a1.first.471 = load i32, ptr %a1.first.addr.470
  %a1.last.addr.472 = getelementptr inbounds i32, ptr %a.bounds.469, i32 1
  %a1.last.473 = load i32, ptr %a1.last.addr.472
  %t474 = sext i32 %a1.first.471 to i64
  %t475 = sext i32 %a1.last.473 to i64
  %t476 = sub i64 %t475, %t474
  %t477 = add i64 %t476, 1
  %t478 = icmp sgt i64 %t474, %t475
  %t479 = select i1 %t478, i64 0, i64 %t477
  %t480 = icmp eq i64 %t468, %t479
  %a.data.481 = extractvalue {ptr, ptr} %t454, 0
  %a.data.482 = extractvalue {ptr, ptr} %fat.457, 0
  %t483 = icmp eq i64 %t468, 0
  %t484 = icmp eq i64 %t479, 0
  %t485 = and i1 %t483, %t484
  store i1 %t480, ptr %t486
  br i1 %t480, label %L199, label %L200
L199:
  %t487 = call i32 @memcmp (ptr %a.data.481, ptr %a.data.482, i64 %t468)
  %t488 = icmp eq i32 %t487, 0
  store i1 %t488, ptr %t486
  br label %L200
L200:
  %t489 = load i1, ptr %t486
  %t490 = or i1 %t485, %t489
  %t491 = zext i1 %t490 to i8
  %t492 = icmp ne i8 %t491, 0
  br i1 %t492, label %L201, label %L202  ; ELSIF cond
L201:
  ; [sparrow-http-compression.adb:98:25]
  ; ASSIGN Any_Weight :=
  %t493 = load i32, ptr %weight_s12356
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t493, ptr %any_weight_s12348  ; assignment
  br label %L192
L202:
  br label %L192
  ; -- END IF
L192:
  br label %L185
L187:
  br label %L185
  ; -- END IF
L185:
  ; [sparrow-http-compression.adb:103:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t495 = load i32, ptr %stop_s12350, !range !8
  %t497 = load {ptr, ptr}, ptr %accept_encoding_s12346
  %a.bounds.498 = extractvalue {ptr, ptr} %t497, 1
  %a1.last.addr.499 = getelementptr inbounds i32, ptr %a.bounds.498, i32 1
  %a1.last.500 = load i32, ptr %a1.last.addr.499
  %t501 = add i32 0, 1
  %t503 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.500, i32 %t501)
  %t504 = extractvalue {i32, i1} %t503, 0
  %t505 = extractvalue {i32, i1} %t503, 1
  br i1 %t505, label %L203, label %L204, !prof !0
L203:
  br label %L108  ; arithmetic overflow
L204:
  %t506 = icmp sge i32 %t495, %t504
  %t507 = zext i1 %t506 to i8
  %t508 = icmp ne i8 %t507, 0
  br i1 %t508, label %L206, label %L205
L206:
  br label %L100
L205:
  ; [sparrow-http-compression.adb:104:13]
  ; ASSIGN Start :=
  %t509 = load i32, ptr %stop_s12350, !range !8
  %t510 = add i32 0, 2
  %t512 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t509, i32 %t510)
  %t513 = extractvalue {i32, i1} %t512, 0
  %t514 = extractvalue {i32, i1} %t512, 1
  br i1 %t514, label %L207, label %L208, !prof !0
L207:
  br label %L108  ; arithmetic overflow
L208:
  %t518 = icmp sge i32 %t513, 1
  %t519 = icmp sle i32 %t513, 2147483647
  %t520 = and i1 %t518, %t519
  br i1 %t520, label %L210, label %L209, !prof !1
L209:
  br label %L108  ; bound check
L210:
  store i32 %t513, ptr %start_s12349  ; assignment
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L98
  ; -- END LOOP (L100)
L100:
  ; [sparrow-http-compression.adb:107:7]
  ; RETURN from Accepts_Gzip
  ; [sparrow-http-compression.adb:107:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t521 = load i32, ptr %gzip_weight_s12347
  %t522 = add i32 0, 0
  %t523 = icmp sge i32 %t521, %t522
  %t524 = zext i1 %t523 to i8
  %t525 = icmp ne i8 %t524, 0
  br i1 %t525, label %L212, label %L213  ; IF expression condition
L212:
  %t526 = load i32, ptr %gzip_weight_s12347
  %t527 = add i32 0, 0
  %t528 = icmp sgt i32 %t526, %t527
  %t529 = zext i1 %t528 to i8
  br label %L214
L214:
  br label %L211
L213:
  %t530 = load i32, ptr %any_weight_s12348
  %t531 = add i32 0, 0
  %t532 = icmp sgt i32 %t530, %t531
  %t533 = zext i1 %t532 to i8
  br label %L215
L215:
  br label %L211
L211:
  %t534 = phi i8 [ %t529, %L214 ], [ %t533, %L215 ]
  ret i8 %t534
}


; ============================================================
; FUNCTION Compressible
  ; [sparrow-http-compression.adb:110:4]
; ============================================================
define i8 @sparrow__http__compression__compressible_s3862502820({ptr, ptr} %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %media_type_s12362 = alloca {ptr, ptr}
  %first_s12363 = alloca i32
  %last_s12364 = alloca i32
  %index_s12365 = alloca i32  ; loop parameter
  %t83 = alloca i32  ; copy-in/copy-out temp
  %t86 = alloca i32  ; copy-in/copy-out temp
  %kind_s12366 = getelementptr i8, ptr %__frame_base, i64 0  ; Kind in the activation record
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.150 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.206 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L217, label %L216, !prof !1  ; stack extent probe
L216:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L217
L217:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %media_type_s12362
  ; [sparrow-http-compression.adb:111:7]
  ; VAR First : i32
  ; [sparrow-http-compression.adb:112:7]
  ; VAR Last : i32
  ; [sparrow-http-compression.adb:114:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %media_type_s12362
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
  br label %Lorelse_check221
Lorelse_check221:
  br i1 %t22, label %Lorelse_done220, label %Lorelse_right219
Lorelse_right219:
  %t24 = load {ptr, ptr}, ptr %media_type_s12362
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = add i32 0, 2147483647  ; Last'LAST
  %t29 = icmp eq i32 %a1.last.27, %t28
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Lorelse_merge222
Lorelse_merge222:
  br label %Lorelse_done220
Lorelse_done220:
  %t32 = phi i1 [ true, %Lorelse_check221 ], [ %t31, %Lorelse_merge222 ]
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L223, label %L224  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L223:
  ; [sparrow-http-compression.adb:115:10]
  ; RETURN from Compressible
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L224:
  br label %L218
  ; -- END IF
L218:
  ; [sparrow-http-compression.adb:117:7]
  ; ASSIGN First :=
  %t37 = load {ptr, ptr}, ptr %media_type_s12362
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  store i32 %a1.first.40, ptr %first_s12363  ; assignment
  ; [sparrow-http-compression.adb:118:7]
  ; ASSIGN Last :=
  %t43 = load {ptr, ptr}, ptr %media_type_s12362
  %a.bounds.44 = extractvalue {ptr, ptr} %t43, 1
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  store i32 %a1.last.46, ptr %last_s12364  ; assignment
  ; [sparrow-http-compression.adb:119:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t48 = load {ptr, ptr}, ptr %media_type_s12362
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.51, %a1.last.53
  br i1 %Index.range.null, label %L228, label %L225, !prof !5  ; -> loop.exit / loop.init
L225:
  store i32 %a1.first.51, ptr %index_s12365
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L226
L226:
  %t56 = load i32, ptr %index_s12365
  ; [sparrow-http-compression.adb:120:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Media_Type (symbol)
  %t57 = load {ptr, ptr}, ptr %media_type_s12362
  %a.data = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = load i32, ptr %index_s12365, !range !7
  %t65 = sext i32 %t64 to i64
  %t66 = sext i32 %a1.first.61 to i64
  %elt.offset = sub nsw i64 %t65, %t66  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t70 = add i8 0, 59
  %t71 = icmp eq i8 %a.elt, %t70
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L230, label %L231  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L230:
  ; [sparrow-http-compression.adb:121:13]
  ; ASSIGN Last :=
  %t74 = load i32, ptr %index_s12365, !range !7
  %t75 = add i32 0, 1
  %t77 = sub nsw i32 %t74, %t75  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t77, ptr %last_s12364  ; assignment
  ; [sparrow-http-compression.adb:122:13]
  ; EXIT (innermost loop)
  br label %L228  ; unconditional exit
L231:
  br label %L229
  ; -- END IF
L229:
  br label %L227
L227:
  %Index.at.last = icmp eq i32 %t56, %a1.last.53
  br i1 %Index.at.last, label %L228, label %L232  ; -> loop.exit / loop.inc
L232:
  %t80 = add nsw i32 %t56, 1
  store i32 %t80, ptr %index_s12365
  br label %L226
L228:
  ; [sparrow-http-compression.adb:125:7]
  ; CALL Trim
  ; apply Trim (procedure)
  %t81 = load {ptr, ptr}, ptr %media_type_s12362
  %t84 = load i32, ptr %first_s12363
  store i32 %t84, ptr %t83  ; copy-in
  %t87 = load i32, ptr %last_s12364
  store i32 %t87, ptr %t86  ; copy-in
  call void @sparrow__http__compression__trim_s3701258035({ptr, ptr} %t81, ptr %t83, ptr %t86)
  %t88 = load i32, ptr %t83  ; copy-out
  %t91 = icmp sge i32 %t88, 1
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L234, label %L233, !prof !1
L233:
  br label %L235
L235:
  %t94 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t94)  ; bound check
  unreachable
L234:
  store i32 %t88, ptr %first_s12363  ; OUT param copy-back
  %t95 = load i32, ptr %t86  ; copy-out
  %t98 = icmp sge i32 %t95, 0
  %t99 = icmp sle i32 %t95, 2147483647
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L237, label %L236, !prof !1
L236:
  br label %L235  ; bound check
L237:
  store i32 %t95, ptr %last_s12364  ; OUT param copy-back
  ; [sparrow-http-compression.adb:126:7]
  ; IF statement
  ; -- evaluate condition
  %t101 = load i32, ptr %first_s12363
  %t102 = load i32, ptr %last_s12364
  %t103 = icmp sgt i32 %t101, %t102
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br i1 %t105, label %L239, label %L240  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L239:
  ; [sparrow-http-compression.adb:127:10]
  ; RETURN from Compressible
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L240:
  br label %L238
  ; -- END IF
L238:
  ; [sparrow-http-compression.adb:129:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-compression.adb:130:10]
  ; CONST Kind : {ptr, ptr}
  ; apply Media_Type (symbol)
  %t107 = load {ptr, ptr}, ptr %media_type_s12362
  %a.data.108 = extractvalue {ptr, ptr} %t107, 0
  %a.bounds.109 = extractvalue {ptr, ptr} %t107, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = load i32, ptr %first_s12363
  %t115 = load i32, ptr %last_s12364
  %t116 = icmp slt i32 %t114, %a1.first.111
  %t117 = icmp sgt i32 %t114, %a1.last.113
  %t118 = or i1 %t116, %t117
  %t119 = icmp slt i32 %t115, %a1.first.111
  %t120 = or i1 %t118, %t119
  %t121 = icmp sgt i32 %t115, %a1.last.113
  %t122 = or i1 %t120, %t121
  %t123 = icmp sle i32 %t114, %t115
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L241, label %L242, !prof !0
L241:
  br label %L235  ; slice bound outside array
L242:
  %t125 = sub i32 %t114, %a1.first.111
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.108, i32 %t125  ; &A (slice'FIRST)
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t114, ptr %a1.first.addr.128
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t115, ptr %a1.last.addr.129
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.132 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.133 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.134 = getelementptr inbounds i32, ptr %a.bounds.133, i32 0
  %a1.first.135 = load i32, ptr %a1.first.addr.134
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.133, i32 1
  %a1.last.137 = load i32, ptr %a1.last.addr.136
  %t138 = sext i32 %a1.first.135 to i64
  %t139 = sext i32 %a1.last.137 to i64
  %t140 = sub i64 %t139, %t138
  %t141 = add i64 %t140, 1
  %t142 = icmp sgt i64 %t138, %t139
  %t143 = select i1 %t142, i64 0, i64 %t141
  %stack.now.144 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.145 = ptrtoint ptr %stack.now.144 to i64
  %frame.reaches = sub i64 %stack.now.addr.145, %t143  ; where this frame reaches
  %stack.floor.147 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.148 = icmp ugt i64 %frame.reaches, %stack.floor.147
  br i1 %stack.fits.148, label %L244, label %L243, !prof !1  ; stack extent probe
L243:
  call void @__ada_stack_check(i64 %t143)  ; storage exhaustion check
  br label %L244
L244:
  %t149 = alloca i8, i64 %t143, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t149)
  call void @llvm.memcpy.p0.p0.i64(ptr %t149, ptr %a.data.132, i64 %t143, i1 false)
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.slot.150, i32 0
  store i32 %a1.first.135, ptr %a1.first.addr.151
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.slot.150, i32 1
  store i32 %a1.last.137, ptr %a1.last.addr.152
  %fat.data.153 = insertvalue {ptr, ptr} undef, ptr %t149, 0
  %fat.154 = insertvalue {ptr, ptr} %fat.data.153, ptr %a.bounds.slot.150, 1
  store {ptr, ptr} %fat.154, ptr %kind_s12366
  store i1 true, ptr @named_s12367.elab  ; Named body elaborated
  store i1 true, ptr @ends_with_s12369.elab  ; Ends_With body elaborated
  ; [sparrow-http-compression.adb:138:10]
  ; RETURN from Compressible
  %t156 = load {ptr, ptr}, ptr %kind_s12366
  %a.bounds.157 = extractvalue {ptr, ptr} %t156, 1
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
  %t168 = add i32 0, 5
  %t170 = sext i32 %t168 to i64
  %t169 = icmp sgt i64 %t167, %t170
  %t171 = zext i1 %t169 to i8
  %t172 = icmp ne i8 %t171, 0
  br label %Landthen_check247
Landthen_check247:
  br i1 %t172, label %Landthen_right245, label %Landthen_done246
Landthen_right245:
  ; apply Equal_Ignoring_Case (function)
  ; apply Kind (symbol)
  %t173 = load {ptr, ptr}, ptr %kind_s12366
  %a.data.174 = extractvalue {ptr, ptr} %t173, 0
  %a.bounds.175 = extractvalue {ptr, ptr} %t173, 1
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %a.bounds.175, i32 0
  %a1.first.177 = load i32, ptr %a1.first.addr.176
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %a.bounds.175, i32 1
  %a1.last.179 = load i32, ptr %a1.last.addr.178
  %t181 = load {ptr, ptr}, ptr %kind_s12366
  %a.bounds.182 = extractvalue {ptr, ptr} %t181, 1
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.182, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %t186 = load {ptr, ptr}, ptr %kind_s12366
  %a.bounds.187 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.187, i32 0
  %a1.first.189 = load i32, ptr %a1.first.addr.188
  %t190 = add i32 0, 4
  %t192 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.189, i32 %t190)
  %t193 = extractvalue {i32, i1} %t192, 0
  %t194 = extractvalue {i32, i1} %t192, 1
  br i1 %t194, label %L248, label %L249, !prof !0
L248:
  br label %L235  ; arithmetic overflow
L249:
  %t195 = icmp slt i32 %a1.first.184, %a1.first.177
  %t196 = icmp sgt i32 %a1.first.184, %a1.last.179
  %t197 = or i1 %t195, %t196
  %t198 = icmp slt i32 %t193, %a1.first.177
  %t199 = or i1 %t197, %t198
  %t200 = icmp sgt i32 %t193, %a1.last.179
  %t201 = or i1 %t199, %t200
  %t202 = icmp sle i32 %a1.first.184, %t193
  %t203 = and i1 %t201, %t202
  br i1 %t203, label %L250, label %L251, !prof !0
L250:
  br label %L235  ; slice bound outside array
L251:
  %t204 = sub i32 %a1.first.184, %a1.first.177
  %slice.data.205 = getelementptr inbounds [1 x i8], ptr %a.data.174, i32 %t204  ; &A (slice'FIRST)
  %a1.first.addr.207 = getelementptr inbounds i32, ptr %a.bounds.slot.206, i32 0
  store i32 %a1.first.184, ptr %a1.first.addr.207
  %a1.last.addr.208 = getelementptr inbounds i32, ptr %a.bounds.slot.206, i32 1
  store i32 %t193, ptr %a1.last.addr.208
  %fat.data.209 = insertvalue {ptr, ptr} undef, ptr %slice.data.205, 0
  %fat.210 = insertvalue {ptr, ptr} %fat.data.209, ptr %a.bounds.slot.206, 1
  %t211 = getelementptr [5 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.212 = insertvalue {ptr, ptr} undef, ptr %t211, 0
  %fat.213 = insertvalue {ptr, ptr} %fat.data.212, ptr @.bnd4, 1
  %t214 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat.210, {ptr, ptr} %fat.213)
  %t215 = icmp ne i8 %t214, 0
  br label %Landthen_merge252
Landthen_merge252:
  br label %Landthen_done246
Landthen_done246:
  %t216 = phi i1 [ false, %Landthen_check247 ], [ %t215, %Landthen_merge252 ]
  %t217 = zext i1 %t216 to i8
  %t218 = icmp ne i8 %t217, 0
  br label %Landthen_check255
Landthen_check255:
  br i1 %t218, label %Landthen_right253, label %Landthen_done254
Landthen_right253:
  ; apply Named (function)
  %t219 = getelementptr [17 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.220 = insertvalue {ptr, ptr} undef, ptr %t219, 0
  %fat.221 = insertvalue {ptr, ptr} %fat.data.220, ptr @.bnd5, 1
  %t222 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.221)
  %t224 = icmp ne i8 %t222, 0
  %t225 = xor i1 %t224, 1
  %t223 = zext i1 %t225 to i8
  %t226 = icmp ne i8 %t223, 0
  br label %Landthen_merge256
Landthen_merge256:
  br label %Landthen_done254
Landthen_done254:
  %t227 = phi i1 [ false, %Landthen_check255 ], [ %t226, %Landthen_merge256 ]
  %t228 = zext i1 %t227 to i8
  %t229 = icmp ne i8 %t228, 0
  br label %Lorelse_check259
Lorelse_check259:
  br i1 %t229, label %Lorelse_done258, label %Lorelse_right257
Lorelse_right257:
  ; apply Named (function)
  %t230 = getelementptr [16 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.231 = insertvalue {ptr, ptr} undef, ptr %t230, 0
  %fat.232 = insertvalue {ptr, ptr} %fat.data.231, ptr @.bnd6, 1
  %t233 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.232)
  %t234 = icmp ne i8 %t233, 0
  br label %Lorelse_merge260
Lorelse_merge260:
  br label %Lorelse_done258
Lorelse_done258:
  %t235 = phi i1 [ true, %Lorelse_check259 ], [ %t234, %Lorelse_merge260 ]
  %t236 = zext i1 %t235 to i8
  %t237 = icmp ne i8 %t236, 0
  br label %Lorelse_check263
Lorelse_check263:
  br i1 %t237, label %Lorelse_done262, label %Lorelse_right261
Lorelse_right261:
  ; apply Named (function)
  %t238 = getelementptr [22 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.239 = insertvalue {ptr, ptr} undef, ptr %t238, 0
  %fat.240 = insertvalue {ptr, ptr} %fat.data.239, ptr @.bnd7, 1
  %t241 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.240)
  %t242 = icmp ne i8 %t241, 0
  br label %Lorelse_merge264
Lorelse_merge264:
  br label %Lorelse_done262
Lorelse_done262:
  %t243 = phi i1 [ true, %Lorelse_check263 ], [ %t242, %Lorelse_merge264 ]
  %t244 = zext i1 %t243 to i8
  %t245 = icmp ne i8 %t244, 0
  br label %Lorelse_check267
Lorelse_check267:
  br i1 %t245, label %Lorelse_done266, label %Lorelse_right265
Lorelse_right265:
  ; apply Named (function)
  %t246 = getelementptr [24 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.247 = insertvalue {ptr, ptr} undef, ptr %t246, 0
  %fat.248 = insertvalue {ptr, ptr} %fat.data.247, ptr @.bnd8, 1
  %t249 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.248)
  %t250 = icmp ne i8 %t249, 0
  br label %Lorelse_merge268
Lorelse_merge268:
  br label %Lorelse_done266
Lorelse_done266:
  %t251 = phi i1 [ true, %Lorelse_check267 ], [ %t250, %Lorelse_merge268 ]
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br label %Lorelse_check271
Lorelse_check271:
  br i1 %t253, label %Lorelse_done270, label %Lorelse_right269
Lorelse_right269:
  ; apply Named (function)
  %t254 = getelementptr [15 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.255 = insertvalue {ptr, ptr} undef, ptr %t254, 0
  %fat.256 = insertvalue {ptr, ptr} %fat.data.255, ptr @.bnd9, 1
  %t257 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.256)
  %t258 = icmp ne i8 %t257, 0
  br label %Lorelse_merge272
Lorelse_merge272:
  br label %Lorelse_done270
Lorelse_done270:
  %t259 = phi i1 [ true, %Lorelse_check271 ], [ %t258, %Lorelse_merge272 ]
  %t260 = zext i1 %t259 to i8
  %t261 = icmp ne i8 %t260, 0
  br label %Lorelse_check275
Lorelse_check275:
  br i1 %t261, label %Lorelse_done274, label %Lorelse_right273
Lorelse_right273:
  ; apply Named (function)
  %t262 = getelementptr [16 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.263 = insertvalue {ptr, ptr} undef, ptr %t262, 0
  %fat.264 = insertvalue {ptr, ptr} %fat.data.263, ptr @.bnd10, 1
  %t265 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.264)
  %t266 = icmp ne i8 %t265, 0
  br label %Lorelse_merge276
Lorelse_merge276:
  br label %Lorelse_done274
Lorelse_done274:
  %t267 = phi i1 [ true, %Lorelse_check275 ], [ %t266, %Lorelse_merge276 ]
  %t268 = zext i1 %t267 to i8
  %t269 = icmp ne i8 %t268, 0
  br label %Lorelse_check279
Lorelse_check279:
  br i1 %t269, label %Lorelse_done278, label %Lorelse_right277
Lorelse_right277:
  ; apply Named (function)
  %t270 = getelementptr [13 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.271 = insertvalue {ptr, ptr} undef, ptr %t270, 0
  %fat.272 = insertvalue {ptr, ptr} %fat.data.271, ptr @.bnd11, 1
  %t273 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.272)
  %t274 = icmp ne i8 %t273, 0
  br label %Lorelse_merge280
Lorelse_merge280:
  br label %Lorelse_done278
Lorelse_done278:
  %t275 = phi i1 [ true, %Lorelse_check279 ], [ %t274, %Lorelse_merge280 ]
  %t276 = zext i1 %t275 to i8
  %t277 = icmp ne i8 %t276, 0
  br label %Lorelse_check283
Lorelse_check283:
  br i1 %t277, label %Lorelse_done282, label %Lorelse_right281
Lorelse_right281:
  ; apply Named (function)
  %t278 = getelementptr [12 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.279 = insertvalue {ptr, ptr} undef, ptr %t278, 0
  %fat.280 = insertvalue {ptr, ptr} %fat.data.279, ptr @.bnd12, 1
  %t281 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.280)
  %t282 = icmp ne i8 %t281, 0
  br label %Lorelse_merge284
Lorelse_merge284:
  br label %Lorelse_done282
Lorelse_done282:
  %t283 = phi i1 [ true, %Lorelse_check283 ], [ %t282, %Lorelse_merge284 ]
  %t284 = zext i1 %t283 to i8
  %t285 = icmp ne i8 %t284, 0
  br label %Lorelse_check287
Lorelse_check287:
  br i1 %t285, label %Lorelse_done286, label %Lorelse_right285
Lorelse_right285:
  ; apply Named (function)
  %t286 = getelementptr [8 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.287 = insertvalue {ptr, ptr} undef, ptr %t286, 0
  %fat.288 = insertvalue {ptr, ptr} %fat.data.287, ptr @.bnd13, 1
  %t289 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.288)
  %t290 = icmp ne i8 %t289, 0
  br label %Lorelse_merge288
Lorelse_merge288:
  br label %Lorelse_done286
Lorelse_done286:
  %t291 = phi i1 [ true, %Lorelse_check287 ], [ %t290, %Lorelse_merge288 ]
  %t292 = zext i1 %t291 to i8
  %t293 = icmp ne i8 %t292, 0
  br label %Lorelse_check291
Lorelse_check291:
  br i1 %t293, label %Lorelse_done290, label %Lorelse_right289
Lorelse_right289:
  ; apply Named (function)
  %t294 = getelementptr [8 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.295 = insertvalue {ptr, ptr} undef, ptr %t294, 0
  %fat.296 = insertvalue {ptr, ptr} %fat.data.295, ptr @.bnd14, 1
  %t297 = call i8 @named_s12367(ptr %__frame_base, {ptr, ptr} %fat.296)
  %t298 = icmp ne i8 %t297, 0
  br label %Lorelse_merge292
Lorelse_merge292:
  br label %Lorelse_done290
Lorelse_done290:
  %t299 = phi i1 [ true, %Lorelse_check291 ], [ %t298, %Lorelse_merge292 ]
  %t300 = zext i1 %t299 to i8
  %t301 = icmp ne i8 %t300, 0
  br label %Lorelse_check295
Lorelse_check295:
  br i1 %t301, label %Lorelse_done294, label %Lorelse_right293
Lorelse_right293:
  ; apply Ends_With (function)
  %t302 = getelementptr [5 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.303 = insertvalue {ptr, ptr} undef, ptr %t302, 0
  %fat.304 = insertvalue {ptr, ptr} %fat.data.303, ptr @.bnd15, 1
  %t305 = call i8 @ends_with_s12369(ptr %__frame_base, {ptr, ptr} %fat.304)
  %t306 = icmp ne i8 %t305, 0
  br label %Lorelse_merge296
Lorelse_merge296:
  br label %Lorelse_done294
Lorelse_done294:
  %t307 = phi i1 [ true, %Lorelse_check295 ], [ %t306, %Lorelse_merge296 ]
  %t308 = zext i1 %t307 to i8
  %t309 = icmp ne i8 %t308, 0
  br label %Lorelse_check299
Lorelse_check299:
  br i1 %t309, label %Lorelse_done298, label %Lorelse_right297
Lorelse_right297:
  ; apply Ends_With (function)
  %t310 = getelementptr [4 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.311 = insertvalue {ptr, ptr} undef, ptr %t310, 0
  %fat.312 = insertvalue {ptr, ptr} %fat.data.311, ptr @.bnd16, 1
  %t313 = call i8 @ends_with_s12369(ptr %__frame_base, {ptr, ptr} %fat.312)
  %t314 = icmp ne i8 %t313, 0
  br label %Lorelse_merge300
Lorelse_merge300:
  br label %Lorelse_done298
Lorelse_done298:
  %t315 = phi i1 [ true, %Lorelse_check299 ], [ %t314, %Lorelse_merge300 ]
  %t316 = zext i1 %t315 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t316
}


; ============================================================
; FUNCTION Ends_With (nested)
  ; [sparrow-http-compression.adb:134:10]
; ============================================================
define internal i8 @ends_with_s12369(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %suffix_s12370 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L302, label %L301, !prof !1  ; stack extent probe
L301:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L302
L302:
  %__frame.kind_s12366 = getelementptr i8, ptr %__parent_frame, i64 0
  store {ptr, ptr} %p0, ptr %suffix_s12370
  ; [sparrow-http-compression.adb:136:13]
  ; RETURN from Ends_With
  %t6 = load {ptr, ptr}, ptr %__frame.kind_s12366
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
  %t19 = load {ptr, ptr}, ptr %suffix_s12370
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
  %t31 = icmp sgt i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check305
Landthen_check305:
  br i1 %t33, label %Landthen_right303, label %Landthen_done304
Landthen_right303:
  %t35 = load {ptr, ptr}, ptr %__frame.kind_s12366
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = add i32 0, 2147483647  ; Last'LAST
  %t40 = icmp slt i32 %a1.last.38, %t39
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br label %Landthen_merge306
Landthen_merge306:
  br label %Landthen_done304
Landthen_done304:
  %t43 = phi i1 [ false, %Landthen_check305 ], [ %t42, %Landthen_merge306 ]
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_check309
Landthen_check309:
  br i1 %t45, label %Landthen_right307, label %Landthen_done308
Landthen_right307:
  ; apply Equal_Ignoring_Case (function)
  ; apply Kind (symbol)
  %t46 = load {ptr, ptr}, ptr %__frame.kind_s12366
  %a.data = extractvalue {ptr, ptr} %t46, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %t46, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t54 = load {ptr, ptr}, ptr %__frame.kind_s12366
  %a.bounds.55 = extractvalue {ptr, ptr} %t54, 1
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t59 = load {ptr, ptr}, ptr %suffix_s12370
  %a.bounds.60 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %t65 = sext i32 %a1.first.62 to i64
  %t66 = sext i32 %a1.last.64 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t72 = sext i32 %a1.last.57 to i64
  %t73 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t72, i64 %t70)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L310, label %L311, !prof !0
L310:
  br label %L312
L312:
  %t76 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t76)  ; arithmetic overflow
  unreachable
L311:
  %t77 = add i32 0, 1
  %t79 = sext i32 %t77 to i64
  %t80 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t74, i64 %t79)
  %t81 = extractvalue {i64, i1} %t80, 0
  %t82 = extractvalue {i64, i1} %t80, 1
  br i1 %t82, label %L313, label %L314, !prof !0
L313:
  br label %L312  ; arithmetic overflow
L314:
  %t84 = load {ptr, ptr}, ptr %__frame.kind_s12366
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = trunc i64 %t81 to i32
  %t89 = icmp slt i32 %t88, %a1.first.50
  %t90 = icmp sgt i32 %t88, %a1.last.52
  %t91 = or i1 %t89, %t90
  %t92 = icmp slt i32 %a1.last.87, %a1.first.50
  %t93 = or i1 %t91, %t92
  %t94 = icmp sgt i32 %a1.last.87, %a1.last.52
  %t95 = or i1 %t93, %t94
  %t96 = icmp sle i32 %t88, %a1.last.87
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L315, label %L316, !prof !0
L315:
  br label %L312  ; slice bound outside array
L316:
  %t98 = sub i32 %t88, %a1.first.50
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t98  ; &A (slice'FIRST)
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t88, ptr %a1.first.addr.101
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.87, ptr %a1.last.addr.102
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t105 = load {ptr, ptr}, ptr %suffix_s12370
  %t106 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat, {ptr, ptr} %t105)
  %t107 = icmp ne i8 %t106, 0
  br label %Landthen_merge317
Landthen_merge317:
  br label %Landthen_done308
Landthen_done308:
  %t108 = phi i1 [ false, %Landthen_check309 ], [ %t107, %Landthen_merge317 ]
  %t109 = zext i1 %t108 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t109
}


; ============================================================
; FUNCTION Named (nested)
  ; [sparrow-http-compression.adb:132:10]
; ============================================================
define internal i8 @named_s12367(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %name_s12368 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L319, label %L318, !prof !1  ; stack extent probe
L318:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L319
L319:
  %__frame.kind_s12366 = getelementptr i8, ptr %__parent_frame, i64 0
  store {ptr, ptr} %p0, ptr %name_s12368
  ; [sparrow-http-compression.adb:132:86]
  ; RETURN from Named
  ; apply Equal_Ignoring_Case (function)
  %t5 = load {ptr, ptr}, ptr %__frame.kind_s12366
  %t6 = load {ptr, ptr}, ptr %name_s12368
  %t7 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t5, {ptr, ptr} %t6)
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t7
}


; ============================================================
; FUNCTION Contains_Folded
  ; [sparrow-http-compression.adb:148:4]
; ============================================================
define i8 @sparrow__http__compression__contains_folded_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %text_s12372 = alloca {ptr, ptr}
  %part_s12373 = alloca {ptr, ptr}
  %start_s12374 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L321, label %L320, !prof !1  ; stack extent probe
L320:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L321
L321:
  store {ptr, ptr} %p0, ptr %text_s12372
  store {ptr, ptr} %p1, ptr %part_s12373
  ; [sparrow-http-compression.adb:150:7]
  ; FOR Start IN  ... LOOP
  ; -- storage for loop parameter Start
  ; -- compute range bounds
  %t6 = load {ptr, ptr}, ptr %text_s12372
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t11 = load {ptr, ptr}, ptr %text_s12372
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = load {ptr, ptr}, ptr %part_s12373
  %a.bounds.17 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %t22 = sext i32 %a1.first.19 to i64
  %t23 = sext i32 %a1.last.21 to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t29 = sext i32 %a1.last to i64
  %t30 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t29, i64 %t27)
  %t31 = extractvalue {i64, i1} %t30, 0
  %t32 = extractvalue {i64, i1} %t30, 1
  br i1 %t32, label %L322, label %L323, !prof !0
L322:
  br label %L324
L324:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; arithmetic overflow
  unreachable
L323:
  %t34 = add i32 0, 1
  %t36 = sext i32 %t34 to i64
  %t37 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t31, i64 %t36)
  %t38 = extractvalue {i64, i1} %t37, 0
  %t39 = extractvalue {i64, i1} %t37, 1
  br i1 %t39, label %L325, label %L326, !prof !0
L325:
  br label %L324  ; arithmetic overflow
L326:
  %t42 = sext i32 -2147483648 to i64
  %t43 = sext i32 2147483647 to i64
  %t44 = icmp sge i64 %t38, %t42
  %t45 = icmp sle i64 %t38, %t43
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L328, label %L327, !prof !1
L327:
  br label %L324  ; bound check
L328:
  %t47 = trunc i64 %t38 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Start.range.null = icmp sgt i32 %a1.first, %t47
  br i1 %Start.range.null, label %L332, label %L329, !prof !5  ; -> loop.exit / loop.init
L329:
  store i32 %a1.first, ptr %start_s12374
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L330
L330:
  %t50 = load i32, ptr %start_s12374
  ; [sparrow-http-compression.adb:151:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Equal_Ignoring_Case (function)
  ; apply Text (symbol)
  %t51 = load {ptr, ptr}, ptr %text_s12372
  %a.data = extractvalue {ptr, ptr} %t51, 0
  %a.bounds.53 = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t58 = load i32, ptr %start_s12374, !range !7
  %t59 = load i32, ptr %start_s12374, !range !7
  %t61 = load {ptr, ptr}, ptr %part_s12373
  %a.bounds.62 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = sext i32 %a1.first.64 to i64
  %t68 = sext i32 %a1.last.66 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t74 = sext i32 %t59 to i64
  %t75 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t74, i64 %t72)
  %t76 = extractvalue {i64, i1} %t75, 0
  %t77 = extractvalue {i64, i1} %t75, 1
  br i1 %t77, label %L334, label %L335, !prof !0
L334:
  br label %L324  ; arithmetic overflow
L335:
  %t78 = add i32 0, 1
  %t80 = sext i32 %t78 to i64
  %t81 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t76, i64 %t80)
  %t82 = extractvalue {i64, i1} %t81, 0
  %t83 = extractvalue {i64, i1} %t81, 1
  br i1 %t83, label %L336, label %L337, !prof !0
L336:
  br label %L324  ; arithmetic overflow
L337:
  %t84 = trunc i64 %t82 to i32
  %t85 = icmp slt i32 %t58, %a1.first.55
  %t86 = icmp sgt i32 %t58, %a1.last.57
  %t87 = or i1 %t85, %t86
  %t88 = icmp slt i32 %t84, %a1.first.55
  %t89 = or i1 %t87, %t88
  %t90 = icmp sgt i32 %t84, %a1.last.57
  %t91 = or i1 %t89, %t90
  %t92 = icmp sle i32 %t58, %t84
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L338, label %L339, !prof !0
L338:
  br label %L324  ; slice bound outside array
L339:
  %t94 = sub i32 %t58, %a1.first.55
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t94  ; &A (slice'FIRST)
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t58, ptr %a1.first.addr.97
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t84, ptr %a1.last.addr.98
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t101 = load {ptr, ptr}, ptr %part_s12373
  %t102 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat, {ptr, ptr} %t101)
  %t103 = icmp ne i8 %t102, 0
  br i1 %t103, label %L340, label %L341  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L340:
  ; [sparrow-http-compression.adb:152:13]
  ; RETURN from Contains_Folded
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L341:
  br label %L333
  ; -- END IF
L333:
  br label %L331
L331:
  %Start.at.last = icmp eq i32 %t50, %t47
  br i1 %Start.at.last, label %L332, label %L342  ; -> loop.exit / loop.inc
L342:
  %t106 = add nsw i32 %t50, 1
  store i32 %t106, ptr %start_s12374
  br label %L330
L332:
  ; [sparrow-http-compression.adb:155:7]
  ; RETURN from Contains_Folded
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; PROCEDURE Apply
  ; [sparrow-http-compression.adb:158:4]
; ============================================================
define void @sparrow__http__compression__apply_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %length_s12377 = alloca i32
  %t36 = alloca i1  ; membership choices
  %t112 = alloca i1  ; whether the elements agree
  %ss.mark.137 = alloca { ptr, i64, i64 }
  %vary_s12378 = alloca {ptr, ptr}
  %t176 = alloca i1  ; whether the elements agree
  %t222 = alloca i1  ; whether the elements agree
  %ss.mark.313 = alloca { ptr, i64, i64 }
  %item_s12379 = alloca ptr, align 8
  %last_s12380 = alloca i32
  %fits_s12381 = alloca i8, align 4
  %padding_s12382 = alloca i32
  %t316 = alloca ptr
  %t319 = alloca ptr  ; copy-in/copy-out temp
  %t372 = alloca {ptr, ptr}  ; copy-in/copy-out temp
  %t419 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.507 = alloca [2 x i32]  ; bounds for 1 dims
  %t512 = alloca {ptr, ptr}  ; by-ref fat ptr for slice actual
  %t514 = alloca i32  ; copy-in/copy-out temp
  %t517 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.578 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.590 = alloca { ptr, i64, i64 }
  %tag_s12383 = alloca {ptr, ptr}
  %t714 = alloca ptr  ; copy-in/copy-out temp
  %t721 = alloca [220 x i8]  ; what a bare raise raises again
  %t723 = alloca ptr  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L344, label %L343, !prof !1  ; stack extent probe
L343:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L344
L344:
  %request_s12375 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s12376 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-compression.adb:159:7]
  ; CONST Length : i32
  %t8 = getelementptr i8, ptr %response_s12376, i64 23  ; field
  %t9 = getelementptr i8, ptr %t8, i64 16  ; field
  %t10 = load i32, ptr %t9  ; .Length
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t10, ptr %length_s12377
  ; [sparrow-http-compression.adb:162:7]
  ; IF statement
  ; -- evaluate condition
  ; apply /= (function)
  %t12 = getelementptr i8, ptr %response_s12376, i64 45  ; field
  %t13 = load i8, ptr %t12  ; .Mode
  %t15 = icmp ne i8 %t13, 0
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Lorelse_check348
Lorelse_check348:
  br i1 %t17, label %Lorelse_done347, label %Lorelse_right346
Lorelse_right346:
  %t19 = getelementptr i8, ptr %response_s12376, i64 0  ; field
  %t20 = load i16, ptr %t19  ; .Status
  %t21 = add i32 0, 200
  %t22 = add i32 0, 299
  %t23 = sext i16 %t20 to i32
  %t24 = icmp sge i32 %t23, %t21
  %t25 = icmp sle i32 %t23, %t22
  %t26 = and i1 %t24, %t25
  %t27 = xor i1 %t26, 1
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Lorelse_merge349
Lorelse_merge349:
  br label %Lorelse_done347
Lorelse_done347:
  %t30 = phi i1 [ true, %Lorelse_check348 ], [ %t29, %Lorelse_merge349 ]
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Lorelse_check352
Lorelse_check352:
  br i1 %t32, label %Lorelse_done351, label %Lorelse_right350
Lorelse_right350:
  %t34 = getelementptr i8, ptr %response_s12376, i64 0  ; field
  %t35 = load i16, ptr %t34  ; .Status
  store i1 true, ptr %t36
  %t38 = icmp eq i16 %t35, 204
  %t39 = xor i1 %t38, 1
  %t40 = load i1, ptr %t36
  %t41 = and i1 %t40, %t39
  store i1 %t41, ptr %t36
  %t42 = load i1, ptr %t36
  br i1 %t42, label %L354, label %L353  ; try the next choice while none has matched
L354:
  %t44 = icmp eq i16 %t35, 206
  %t45 = xor i1 %t44, 1
  %t46 = load i1, ptr %t36
  %t47 = and i1 %t46, %t45
  store i1 %t47, ptr %t36
  br label %L353
L353:
  %t48 = load i1, ptr %t36
  %t49 = xor i1 %t48, 1
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br label %Lorelse_merge355
Lorelse_merge355:
  br label %Lorelse_done351
Lorelse_done351:
  %t52 = phi i1 [ true, %Lorelse_check352 ], [ %t51, %Lorelse_merge355 ]
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br label %Lorelse_check358
Lorelse_check358:
  br i1 %t54, label %Lorelse_done357, label %Lorelse_right356
Lorelse_right356:
  %t55 = load i32, ptr %length_s12377, !range !8
  %t57 = icmp slt i32 %t55, 1024
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br label %Lorelse_merge359
Lorelse_merge359:
  br label %Lorelse_done357
Lorelse_done357:
  %t60 = phi i1 [ true, %Lorelse_check358 ], [ %t59, %Lorelse_merge359 ]
  %t61 = zext i1 %t60 to i8
  %t62 = icmp ne i8 %t61, 0
  br label %Lorelse_check362
Lorelse_check362:
  br i1 %t62, label %Lorelse_done361, label %Lorelse_right360
Lorelse_right360:
  ; apply Compressible (function)
  ; apply Header (function)
  %t64 = getelementptr [12 x i8], ptr @.str17, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd17, 1
  %t67 = call {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr %response_s12376, {ptr, ptr} %fat)
  %t68 = call i8 @sparrow__http__compression__compressible_s3862502820({ptr, ptr} %t67)
  %t70 = icmp ne i8 %t68, 0
  %t71 = xor i1 %t70, 1
  %t69 = zext i1 %t71 to i8
  %t72 = icmp ne i8 %t69, 0
  br label %Lorelse_merge363
Lorelse_merge363:
  br label %Lorelse_done361
Lorelse_done361:
  %t73 = phi i1 [ true, %Lorelse_check362 ], [ %t72, %Lorelse_merge363 ]
  %t74 = zext i1 %t73 to i8
  %t75 = icmp ne i8 %t74, 0
  br label %Lorelse_check366
Lorelse_check366:
  br i1 %t75, label %Lorelse_done365, label %Lorelse_right364
Lorelse_right364:
  ; apply Header (function)
  %t77 = getelementptr [16 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %t77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr @.bnd18, 1
  %t80 = call {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr %response_s12376, {ptr, ptr} %fat.79)
  %t81 = getelementptr [0 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.82 = insertvalue {ptr, ptr} undef, ptr %t81, 0
  %fat.83 = insertvalue {ptr, ptr} %fat.data.82, ptr @.bnd19, 1
  %a.bounds = extractvalue {ptr, ptr} %t80, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t89 = sext i32 %a1.first to i64
  %t90 = sext i32 %a1.last to i64
  %t91 = sub i64 %t90, %t89
  %t92 = add i64 %t91, 1
  %t93 = icmp sgt i64 %t89, %t90
  %t94 = select i1 %t93, i64 0, i64 %t92
  %a.bounds.95 = extractvalue {ptr, ptr} %fat.83, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = sext i32 %a1.first.97 to i64
  %t101 = sext i32 %a1.last.99 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = icmp eq i64 %t94, %t105
  %a.data = extractvalue {ptr, ptr} %t80, 0
  %a.data.108 = extractvalue {ptr, ptr} %fat.83, 0
  %t109 = icmp eq i64 %t94, 0
  %t110 = icmp eq i64 %t105, 0
  %t111 = and i1 %t109, %t110
  store i1 %t106, ptr %t112
  br i1 %t106, label %L367, label %L368
L367:
  %t113 = call i32 @memcmp (ptr %a.data, ptr %a.data.108, i64 %t94)
  %t114 = icmp eq i32 %t113, 0
  store i1 %t114, ptr %t112
  br label %L368
L368:
  %t115 = load i1, ptr %t112
  %t116 = or i1 %t111, %t115
  %t117 = xor i1 %t116, 1
  %t118 = zext i1 %t117 to i8
  %t119 = icmp ne i8 %t118, 0
  br label %Lorelse_merge369
Lorelse_merge369:
  br label %Lorelse_done365
Lorelse_done365:
  %t120 = phi i1 [ true, %Lorelse_check366 ], [ %t119, %Lorelse_merge369 ]
  %t121 = zext i1 %t120 to i8
  %t122 = icmp ne i8 %t121, 0
  br label %Lorelse_check372
Lorelse_check372:
  br i1 %t122, label %Lorelse_done371, label %Lorelse_right370
Lorelse_right370:
  ; apply Contains_Folded (function)
  ; apply Header (function)
  %t124 = getelementptr [13 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.125 = insertvalue {ptr, ptr} undef, ptr %t124, 0
  %fat.126 = insertvalue {ptr, ptr} %fat.data.125, ptr @.bnd20, 1
  %t127 = call {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr %response_s12376, {ptr, ptr} %fat.126)
  %t128 = getelementptr [12 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.129 = insertvalue {ptr, ptr} undef, ptr %t128, 0
  %fat.130 = insertvalue {ptr, ptr} %fat.data.129, ptr @.bnd21, 1
  %t131 = call i8 @sparrow__http__compression__contains_folded_s3429916118({ptr, ptr} %t127, {ptr, ptr} %fat.130)
  %t132 = icmp ne i8 %t131, 0
  br label %Lorelse_merge373
Lorelse_merge373:
  br label %Lorelse_done371
Lorelse_done371:
  %t133 = phi i1 [ true, %Lorelse_check372 ], [ %t132, %Lorelse_merge373 ]
  %t134 = zext i1 %t133 to i8
  %t135 = icmp ne i8 %t134, 0
  br i1 %t135, label %L374, label %L375  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L374:
  ; [sparrow-http-compression.adb:168:10]
  ; RETURN from Apply
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L375:
  br label %L345
  ; -- END IF
L345:
  ; [sparrow-http-compression.adb:171:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.138 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.138, ptr %ss.mark.137
  ; [sparrow-http-compression.adb:172:10]
  ; CONST Vary : {ptr, ptr}
  ; apply Header (function)
  %t140 = getelementptr [4 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t140, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr @.bnd22, 1
  %t143 = call {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr %response_s12376, {ptr, ptr} %fat.142)
  store {ptr, ptr} %t143, ptr %vary_s12378  ; the object IS the result
  ; [sparrow-http-compression.adb:174:10]
  ; IF statement
  ; -- evaluate condition
  %t144 = load {ptr, ptr}, ptr %vary_s12378
  %t145 = getelementptr [0 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.146 = insertvalue {ptr, ptr} undef, ptr %t145, 0
  %fat.147 = insertvalue {ptr, ptr} %fat.data.146, ptr @.bnd23, 1
  %a.bounds.148 = extractvalue {ptr, ptr} %t144, 1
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
  %a.bounds.159 = extractvalue {ptr, ptr} %fat.147, 1
  %a1.first.addr.160 = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  %a1.first.161 = load i32, ptr %a1.first.addr.160
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.159, i32 1
  %a1.last.163 = load i32, ptr %a1.last.addr.162
  %t164 = sext i32 %a1.first.161 to i64
  %t165 = sext i32 %a1.last.163 to i64
  %t166 = sub i64 %t165, %t164
  %t167 = add i64 %t166, 1
  %t168 = icmp sgt i64 %t164, %t165
  %t169 = select i1 %t168, i64 0, i64 %t167
  %t170 = icmp eq i64 %t158, %t169
  %a.data.171 = extractvalue {ptr, ptr} %t144, 0
  %a.data.172 = extractvalue {ptr, ptr} %fat.147, 0
  %t173 = icmp eq i64 %t158, 0
  %t174 = icmp eq i64 %t169, 0
  %t175 = and i1 %t173, %t174
  store i1 %t170, ptr %t176
  br i1 %t170, label %L377, label %L378
L377:
  %t177 = call i32 @memcmp (ptr %a.data.171, ptr %a.data.172, i64 %t158)
  %t178 = icmp eq i32 %t177, 0
  store i1 %t178, ptr %t176
  br label %L378
L378:
  %t179 = load i1, ptr %t176
  %t180 = or i1 %t175, %t179
  %t181 = zext i1 %t180 to i8
  %t182 = icmp ne i8 %t181, 0
  br i1 %t182, label %L379, label %L380  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L379:
  ; [sparrow-http-compression.adb:175:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t184 = getelementptr [4 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t184, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr @.bnd24, 1
  %t187 = getelementptr [15 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.188 = insertvalue {ptr, ptr} undef, ptr %t187, 0
  %fat.189 = insertvalue {ptr, ptr} %fat.data.188, ptr @.bnd25, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12376, {ptr, ptr} %fat.186, {ptr, ptr} %fat.189)
  br label %L376

  ; -- ELSIF #1
  ; [sparrow-http-compression.adb:176:10]
L380:
  %t190 = load {ptr, ptr}, ptr %vary_s12378
  %t191 = getelementptr [1 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.192 = insertvalue {ptr, ptr} undef, ptr %t191, 0
  %fat.193 = insertvalue {ptr, ptr} %fat.data.192, ptr @.bnd26, 1
  %a.bounds.194 = extractvalue {ptr, ptr} %t190, 1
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
  %a.bounds.205 = extractvalue {ptr, ptr} %fat.193, 1
  %a1.first.addr.206 = getelementptr inbounds i32, ptr %a.bounds.205, i32 0
  %a1.first.207 = load i32, ptr %a1.first.addr.206
  %a1.last.addr.208 = getelementptr inbounds i32, ptr %a.bounds.205, i32 1
  %a1.last.209 = load i32, ptr %a1.last.addr.208
  %t210 = sext i32 %a1.first.207 to i64
  %t211 = sext i32 %a1.last.209 to i64
  %t212 = sub i64 %t211, %t210
  %t213 = add i64 %t212, 1
  %t214 = icmp sgt i64 %t210, %t211
  %t215 = select i1 %t214, i64 0, i64 %t213
  %t216 = icmp eq i64 %t204, %t215
  %a.data.217 = extractvalue {ptr, ptr} %t190, 0
  %a.data.218 = extractvalue {ptr, ptr} %fat.193, 0
  %t219 = icmp eq i64 %t204, 0
  %t220 = icmp eq i64 %t215, 0
  %t221 = and i1 %t219, %t220
  store i1 %t216, ptr %t222
  br i1 %t216, label %L381, label %L382
L381:
  %t223 = call i32 @memcmp (ptr %a.data.217, ptr %a.data.218, i64 %t204)
  %t224 = icmp eq i32 %t223, 0
  store i1 %t224, ptr %t222
  br label %L382
L382:
  %t225 = load i1, ptr %t222
  %t226 = or i1 %t221, %t225
  %t227 = xor i1 %t226, 1
  %t228 = zext i1 %t227 to i8
  %t229 = icmp ne i8 %t228, 0
  br label %Landthen_check385
Landthen_check385:
  br i1 %t229, label %Landthen_right383, label %Landthen_done384
Landthen_right383:
  ; apply Contains_Folded (function)
  %t230 = load {ptr, ptr}, ptr %vary_s12378
  %t231 = getelementptr [15 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.232 = insertvalue {ptr, ptr} undef, ptr %t231, 0
  %fat.233 = insertvalue {ptr, ptr} %fat.data.232, ptr @.bnd27, 1
  %t234 = call i8 @sparrow__http__compression__contains_folded_s3429916118({ptr, ptr} %t230, {ptr, ptr} %fat.233)
  %t236 = icmp ne i8 %t234, 0
  %t237 = xor i1 %t236, 1
  %t235 = zext i1 %t237 to i8
  %t238 = icmp ne i8 %t235, 0
  br label %Landthen_merge386
Landthen_merge386:
  br label %Landthen_done384
Landthen_done384:
  %t239 = phi i1 [ false, %Landthen_check385 ], [ %t238, %Landthen_merge386 ]
  %t240 = zext i1 %t239 to i8
  %t241 = icmp ne i8 %t240, 0
  br i1 %t241, label %L387, label %L388  ; ELSIF cond
L387:
  ; [sparrow-http-compression.adb:177:13]
  ; CALL Remove_Header
  ; apply Remove_Header (procedure)
  %t243 = getelementptr [4 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.244 = insertvalue {ptr, ptr} undef, ptr %t243, 0
  %fat.245 = insertvalue {ptr, ptr} %fat.data.244, ptr @.bnd28, 1
  call void @sparrow__http__responses__remove_header_s2600652651(ptr %response_s12376, {ptr, ptr} %fat.245)
  ; [sparrow-http-compression.adb:178:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t247 = getelementptr [4 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.248 = insertvalue {ptr, ptr} undef, ptr %t247, 0
  %fat.249 = insertvalue {ptr, ptr} %fat.data.248, ptr @.bnd29, 1
  %t250 = load {ptr, ptr}, ptr %vary_s12378
  %t251 = getelementptr [17 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.252 = insertvalue {ptr, ptr} undef, ptr %t251, 0
  %fat.253 = insertvalue {ptr, ptr} %fat.data.252, ptr @.bnd30, 1
  %a.bounds.254 = extractvalue {ptr, ptr} %t250, 1
  %a1.first.addr.255 = getelementptr inbounds i32, ptr %a.bounds.254, i32 0
  %a1.first.256 = load i32, ptr %a1.first.addr.255
  %a1.last.addr.257 = getelementptr inbounds i32, ptr %a.bounds.254, i32 1
  %a1.last.258 = load i32, ptr %a1.last.addr.257
  %a.data.259 = extractvalue {ptr, ptr} %t250, 0
  %a.bounds.260 = extractvalue {ptr, ptr} %fat.253, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %a.data.265 = extractvalue {ptr, ptr} %fat.253, 0
  %t266 = sext i32 %a1.first.256 to i64
  %t267 = sext i32 %a1.last.258 to i64
  %t268 = sub i64 %t267, %t266
  %t269 = add i64 %t268, 1
  %t270 = icmp sgt i64 %t266, %t267
  %t271 = select i1 %t270, i64 0, i64 %t269
  %t272 = sext i32 %a1.first.262 to i64
  %t273 = sext i32 %a1.last.264 to i64
  %t274 = sub i64 %t273, %t272
  %t275 = add i64 %t274, 1
  %t276 = icmp sgt i64 %t272, %t273
  %t277 = select i1 %t276, i64 0, i64 %t275
  %t278 = add i64 %t271, %t277
  %t279 = icmp eq i64 %t271, 0
  %t280 = select i1 %t279, i32 %a1.first.262, i32 %a1.first.256  ; result low (null-left → right's low)
  %t281 = sext i32 %t280 to i64
  %t282 = add i64 %t281, %t278
  %t283 = sub i64 %t282, 1  ; low + total_len - 1
  %t284 = sext i32 %a1.last.264 to i64
  %t285 = select i1 %t279, i64 %t284, i64 %t283  ; result high (null-left → right's high)
  %t286 = icmp ne i64 %t278, 0
  %t288 = sext i32 2147483647 to i64
  %t289 = icmp sgt i64 %t285, %t288
  %t290 = and i1 %t289, %t286  ; upper-bound check (non-null result)
  br i1 %t290, label %L389, label %L390, !prof !0
L389:
  br label %L391
L391:
  %t291 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t291)  ; catenation result upper bound exceeds index subtype
  unreachable
L390:
  %a.block.bytes = add i64 %t278, 8  ; bounds and elements together
  %a.bounds.293 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.294 = getelementptr i8, ptr %a.bounds.293, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.294, ptr %a.data.259, i64 %t271, i1 false)
  %t295 = getelementptr i8, ptr %a.data.294, i64 %t271
  call void @llvm.memcpy.p0.p0.i64(ptr %t295, ptr %a.data.265, i64 %t277, i1 false)
  %t296 = trunc i64 %t285 to i32
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.293, i32 0
  store i32 %t280, ptr %a1.first.addr.297
  %a1.last.addr.298 = getelementptr inbounds i32, ptr %a.bounds.293, i32 1
  store i32 %t296, ptr %a1.last.addr.298
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %a.data.294, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr %a.bounds.293, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12376, {ptr, ptr} %fat.249, {ptr, ptr} %fat.300)
  br label %L376
L388:
  br label %L376
  ; -- END IF
L376:
  %ss.mark.held.301 = load { ptr, i64, i64 }, ptr %ss.mark.137
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.301)  ; secondary stack master left
  ; [sparrow-http-compression.adb:181:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Accepts_Gzip (function)
  ; apply Header (function)
  %t303 = getelementptr [15 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.304 = insertvalue {ptr, ptr} undef, ptr %t303, 0
  %fat.305 = insertvalue {ptr, ptr} %fat.data.304, ptr @.bnd31, 1
  %t306 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s12375, {ptr, ptr} %fat.305)
  %t307 = call i8 @sparrow__http__compression__accepts_gzip_s3862502820({ptr, ptr} %t306)
  %t309 = icmp ne i8 %t307, 0
  %t310 = xor i1 %t309, 1
  %t308 = zext i1 %t310 to i8
  %t311 = icmp ne i8 %t308, 0
  br i1 %t311, label %L393, label %L394  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L393:
  ; [sparrow-http-compression.adb:182:10]
  ; RETURN from Apply
  %ss.mark.held.312 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.312)  ; leaving every secondary stack master
  ret void
L394:
  br label %L392
  ; -- END IF
L392:
  ; [sparrow-http-compression.adb:185:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.314 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.314, ptr %ss.mark.313
  ; [sparrow-http-compression.adb:186:10]
  ; VAR Item : ptr
  store ptr null, ptr %item_s12379  ; default null
  ; [sparrow-http-compression.adb:187:10]
  ; VAR Last : i32
  ; [sparrow-http-compression.adb:188:10]
  ; VAR Fits : i8
  ; [sparrow-http-compression.adb:189:10]
  ; VAR Padding : i32
  ; -- setup exception handler for statement part
  %t315 = call ptr @__ada_master_current()
  store ptr %t315, ptr %t316
  br label %L396
L398:
  %t317 = load ptr, ptr %t316
  call void @__ada_master_unwind(ptr %t317)
  br label %L397
L396:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-http-compression.adb:191:10]
  ; CALL Take
  ; apply Take (procedure)
  %t320 = load ptr, ptr %item_s12379
  store ptr %t320, ptr %t319  ; copy-in
  invoke void @sparrow__http__compression__pool__take_s3610405012(ptr %t319)
          to label %L400 unwind label %L399
L400:
  %t321 = load ptr, ptr %t319  ; copy-out
  store ptr %t321, ptr %item_s12379  ; OUT param copy-back
  ; [sparrow-http-compression.adb:192:10]
  ; IF statement
  ; -- evaluate condition
  %t322 = load ptr, ptr %item_s12379
  %t323 = icmp eq ptr %t322, null
  br i1 %t323, label %L402, label %L403, !prof !0
L402:
  %t324 = ptrtoint ptr @__exc.constraint_error to i64
  %t325 = inttoptr i64 %t324 to ptr
  store ptr %t325, ptr @__current_exception  ; access check (null dereference)
  %t326 = load ptr, ptr @__pending_detail
  store ptr %t326, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L403:
  %t327 = getelementptr i8, ptr %t322, i64 262144  ; field
  %t328 = load {ptr, ptr}, ptr %t327  ; .Output
  %t329 = inttoptr i64 0 to ptr
  %t331 = extractvalue {ptr, ptr} %t328, 0
  %t330 = icmp eq ptr %t331, %t329
  %t332 = zext i1 %t330 to i8
  %t333 = icmp ne i8 %t332, 0
  br label %Lorelse_check406
Lorelse_check406:
  br i1 %t333, label %Lorelse_done405, label %Lorelse_right404
Lorelse_right404:
  %t335 = load ptr, ptr %item_s12379
  %t336 = icmp eq ptr %t335, null
  br i1 %t336, label %L407, label %L408, !prof !0
L407:
  %t337 = ptrtoint ptr @__exc.constraint_error to i64
  %t338 = inttoptr i64 %t337 to ptr
  store ptr %t338, ptr @__current_exception  ; access check (null dereference)
  %t339 = load ptr, ptr @__pending_detail
  store ptr %t339, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L408:
  %t340 = getelementptr i8, ptr %t335, i64 262144  ; field
  %t341 = load {ptr, ptr}, ptr %t340  ; .Output
  %a.data.342 = extractvalue {ptr, ptr} %t341, 0
  %t343 = icmp eq ptr %a.data.342, null
  br i1 %t343, label %L409, label %L410, !prof !0
L409:
  %t344 = ptrtoint ptr @__exc.constraint_error to i64
  %t345 = inttoptr i64 %t344 to ptr
  store ptr %t345, ptr @__current_exception  ; access-to-object attribute prefix is null
  %t346 = load ptr, ptr @__pending_detail
  store ptr %t346, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L410:
  %a.bounds.347 = extractvalue {ptr, ptr} %t341, 1
  %a1.first.addr.348 = getelementptr inbounds i32, ptr %a.bounds.347, i32 0
  %a1.first.349 = load i32, ptr %a1.first.addr.348
  %a1.last.addr.350 = getelementptr inbounds i32, ptr %a.bounds.347, i32 1
  %a1.last.351 = load i32, ptr %a1.last.addr.350
  %t352 = sext i32 %a1.first.349 to i64
  %t353 = sext i32 %a1.last.351 to i64
  %t354 = sub i64 %t353, %t352
  %t355 = add i64 %t354, 1
  %t356 = icmp sgt i64 %t352, %t353
  %t357 = select i1 %t356, i64 0, i64 %t355
  %t358 = load i32, ptr %length_s12377, !range !8
  %t360 = sext i32 %t358 to i64
  %t359 = icmp slt i64 %t357, %t360
  %t361 = zext i1 %t359 to i8
  %t362 = icmp ne i8 %t361, 0
  br label %Lorelse_merge411
Lorelse_merge411:
  br label %Lorelse_done405
Lorelse_done405:
  %t363 = phi i1 [ true, %Lorelse_check406 ], [ %t362, %Lorelse_merge411 ]
  %t364 = zext i1 %t363 to i8
  %t365 = icmp ne i8 %t364, 0
  br i1 %t365, label %L412, label %L413  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L412:
  ; [sparrow-http-compression.adb:193:13]
  ; CALL Free
  ; apply Free (procedure)
  %t366 = load ptr, ptr %item_s12379
  %t367 = icmp eq ptr %t366, null
  br i1 %t367, label %L414, label %L415, !prof !0
L414:
  %t368 = ptrtoint ptr @__exc.constraint_error to i64
  %t369 = inttoptr i64 %t368 to ptr
  store ptr %t369, ptr @__current_exception  ; access check (null dereference)
  %t370 = load ptr, ptr @__pending_detail
  store ptr %t370, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L415:
  %t371 = getelementptr i8, ptr %t366, i64 262144  ; field
  %t373 = load {ptr, ptr}, ptr %t371
  store {ptr, ptr} %t373, ptr %t372  ; copy-in
  invoke void @sparrow__buffers__free_s2370060905(ptr %t372)
          to label %L416 unwind label %L399
L416:
  %t374 = load {ptr, ptr}, ptr %t372  ; copy-out
  store {ptr, ptr} %t374, ptr %t371  ; OUT param copy-back
  ; [sparrow-http-compression.adb:194:13]
  ; ASSIGN .Output :=
  %t375 = load ptr, ptr %item_s12379
  %t376 = icmp eq ptr %t375, null
  br i1 %t376, label %L417, label %L418, !prof !0
L417:
  %t377 = ptrtoint ptr @__exc.constraint_error to i64
  %t378 = inttoptr i64 %t377 to ptr
  store ptr %t378, ptr @__current_exception  ; access check (null dereference)
  %t379 = load ptr, ptr @__pending_detail
  store ptr %t379, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L418:
  %t380 = getelementptr i8, ptr %t375, i64 262144  ; field
  %t382 = load i32, ptr %length_s12377, !range !8
  %t383 = icmp sgt i32 1, %t382
  br i1 %t383, label %L419, label %L420
L420:
  %t386 = icmp sge i32 1, 1
  %t387 = icmp sle i32 1, 2147483647
  %t388 = and i1 %t386, %t387
  br i1 %t388, label %L422, label %L421, !prof !1
L421:
  %t389 = ptrtoint ptr @__exc.constraint_error to i64
  %t390 = inttoptr i64 %t389 to ptr
  store ptr %t390, ptr @__current_exception  ; bound check
  %t391 = load ptr, ptr @__pending_detail
  store ptr %t391, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L422:
  %t394 = icmp sge i32 %t382, 1
  %t395 = icmp sle i32 %t382, 2147483647
  %t396 = and i1 %t394, %t395
  br i1 %t396, label %L424, label %L423, !prof !1
L423:
  %t397 = ptrtoint ptr @__exc.constraint_error to i64
  %t398 = inttoptr i64 %t397 to ptr
  store ptr %t398, ptr @__current_exception  ; bound check
  %t399 = load ptr, ptr @__pending_detail
  store ptr %t399, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L424:
  br label %L419
L419:
  %t400 = sext i32 1 to i64
  %t401 = sext i32 %t382 to i64
  %t402 = sub i64 %t401, %t400
  %t403 = add i64 %t402, 1
  %t404 = icmp sgt i64 %t400, %t401
  %t405 = select i1 %t404, i64 0, i64 %t403
  %t406 = add i64 %t405, 8  ; the bounds lead the elements
  %t407 = invoke ptr @__ada_pool_allocate (ptr @__ada_pool.sparrow__buffers__ptr_str, i64 %t406)  ; collection pool
          to label %L425 unwind label %L399
L425:
  %t408 = getelementptr i8, ptr %t407, i64 8  ; past the bounds
  %a1.first.addr.409 = getelementptr inbounds i32, ptr %t407, i32 0
  store i32 1, ptr %a1.first.addr.409
  %a1.last.addr.410 = getelementptr inbounds i32, ptr %t407, i32 1
  store i32 %t382, ptr %a1.last.addr.410
  %fat.data.411 = insertvalue {ptr, ptr} undef, ptr %t408, 0
  %fat.412 = insertvalue {ptr, ptr} %fat.data.411, ptr %t407, 1
  store {ptr, ptr} %fat.412, ptr %t380  ; assignment
  br label %L401
L413:
  br label %L401
  ; -- END IF
L401:
  ; [sparrow-http-compression.adb:197:10]
  ; CALL Draw_Padding
  ; apply Draw_Padding (procedure)
  %t413 = load ptr, ptr %item_s12379
  %t414 = icmp eq ptr %t413, null
  br i1 %t414, label %L426, label %L427, !prof !0
L426:
  %t415 = ptrtoint ptr @__exc.constraint_error to i64
  %t416 = inttoptr i64 %t415 to ptr
  store ptr %t416, ptr @__current_exception  ; access check (null dereference)
  %t417 = load ptr, ptr @__pending_detail
  store ptr %t417, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L427:
  %t420 = load i32, ptr %padding_s12382
  store i32 %t420, ptr %t419  ; copy-in
  invoke void @sparrow__http__compression__pool__draw_padding_s2168691578(ptr %t413, ptr %t419)
          to label %L428 unwind label %L399
L428:
  %t421 = load i32, ptr %t419  ; copy-out
  %t424 = icmp sge i32 %t421, 0
  %t425 = icmp sle i32 %t421, 2147483647
  %t426 = and i1 %t424, %t425
  br i1 %t426, label %L430, label %L429, !prof !1
L429:
  %t427 = ptrtoint ptr @__exc.constraint_error to i64
  %t428 = inttoptr i64 %t427 to ptr
  store ptr %t428, ptr @__current_exception  ; bound check
  %t429 = load ptr, ptr @__pending_detail
  store ptr %t429, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L430:
  store i32 %t421, ptr %padding_s12382  ; OUT param copy-back
  ; [sparrow-http-compression.adb:198:10]
  ; CALL Compress
  ; apply Compress (procedure)
  %t430 = load ptr, ptr %item_s12379
  %t431 = icmp eq ptr %t430, null
  br i1 %t431, label %L431, label %L432, !prof !0
L431:
  %t432 = ptrtoint ptr @__exc.constraint_error to i64
  %t433 = inttoptr i64 %t432 to ptr
  store ptr %t433, ptr @__current_exception  ; access check (null dereference)
  %t434 = load ptr, ptr @__pending_detail
  store ptr %t434, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L432:
  %t435 = getelementptr i8, ptr %t430, i64 0  ; field
  %t437 = getelementptr i8, ptr %response_s12376, i64 23  ; field
  %t438 = getelementptr i8, ptr %t437, i64 0  ; field
  %t439 = load {ptr, ptr}, ptr %t438  ; .Data
  %a.data.440 = extractvalue {ptr, ptr} %t439, 0
  %a.bounds.441 = extractvalue {ptr, ptr} %t439, 1
  %a1.first.addr.442 = getelementptr inbounds i32, ptr %a.bounds.441, i32 0
  %a1.first.443 = load i32, ptr %a1.first.addr.442
  %a1.last.addr.444 = getelementptr inbounds i32, ptr %a.bounds.441, i32 1
  %a1.last.445 = load i32, ptr %a1.last.addr.444
  %t446 = icmp eq ptr %a.data.440, null
  br i1 %t446, label %L433, label %L434, !prof !0
L433:
  %t447 = ptrtoint ptr @__exc.constraint_error to i64
  %t448 = inttoptr i64 %t447 to ptr
  store ptr %t448, ptr @__current_exception  ; access check (null dereference)
  %t449 = load ptr, ptr @__pending_detail
  store ptr %t449, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L434:
  %t450 = add i32 0, 1
  %t451 = load i32, ptr %length_s12377, !range !8
  %t452 = icmp slt i32 %t450, %a1.first.443
  %t453 = icmp sgt i32 %t450, %a1.last.445
  %t454 = or i1 %t452, %t453
  %t455 = icmp slt i32 %t451, %a1.first.443
  %t456 = or i1 %t454, %t455
  %t457 = icmp sgt i32 %t451, %a1.last.445
  %t458 = or i1 %t456, %t457
  %t459 = icmp sle i32 %t450, %t451
  %t460 = and i1 %t458, %t459
  br i1 %t460, label %L435, label %L436, !prof !0
L435:
  %t461 = ptrtoint ptr @__exc.constraint_error to i64
  %t462 = inttoptr i64 %t461 to ptr
  store ptr %t462, ptr @__current_exception  ; slice bound outside array
  %t463 = load ptr, ptr @__pending_detail
  store ptr %t463, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L436:
  %t464 = sub i32 %t450, %a1.first.443
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.440, i32 %t464  ; &A (slice'FIRST)
  %a1.first.addr.467 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t450, ptr %a1.first.addr.467
  %a1.last.addr.468 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t451, ptr %a1.last.addr.468
  %fat.data.469 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.470 = insertvalue {ptr, ptr} %fat.data.469, ptr %a.bounds.slot, 1
  %t471 = load ptr, ptr %item_s12379
  %t472 = icmp eq ptr %t471, null
  br i1 %t472, label %L437, label %L438, !prof !0
L437:
  %t473 = ptrtoint ptr @__exc.constraint_error to i64
  %t474 = inttoptr i64 %t473 to ptr
  store ptr %t474, ptr @__current_exception  ; access check (null dereference)
  %t475 = load ptr, ptr @__pending_detail
  store ptr %t475, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L438:
  %t476 = getelementptr i8, ptr %t471, i64 262144  ; field
  %t477 = load {ptr, ptr}, ptr %t476  ; .Output
  %a.data.478 = extractvalue {ptr, ptr} %t477, 0
  %a.bounds.479 = extractvalue {ptr, ptr} %t477, 1
  %a1.first.addr.480 = getelementptr inbounds i32, ptr %a.bounds.479, i32 0
  %a1.first.481 = load i32, ptr %a1.first.addr.480
  %a1.last.addr.482 = getelementptr inbounds i32, ptr %a.bounds.479, i32 1
  %a1.last.483 = load i32, ptr %a1.last.addr.482
  %t484 = icmp eq ptr %a.data.478, null
  br i1 %t484, label %L439, label %L440, !prof !0
L439:
  %t485 = ptrtoint ptr @__exc.constraint_error to i64
  %t486 = inttoptr i64 %t485 to ptr
  store ptr %t486, ptr @__current_exception  ; access check (null dereference)
  %t487 = load ptr, ptr @__pending_detail
  store ptr %t487, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L440:
  %t488 = add i32 0, 1
  %t489 = load i32, ptr %length_s12377, !range !8
  %t490 = add i32 0, 1
  %t492 = sub nsw i32 %t489, %t490  ; wrapping here is erroneous or impossible
  %t493 = icmp slt i32 %t488, %a1.first.481
  %t494 = icmp sgt i32 %t488, %a1.last.483
  %t495 = or i1 %t493, %t494
  %t496 = icmp slt i32 %t492, %a1.first.481
  %t497 = or i1 %t495, %t496
  %t498 = icmp sgt i32 %t492, %a1.last.483
  %t499 = or i1 %t497, %t498
  %t500 = icmp sle i32 %t488, %t492
  %t501 = and i1 %t499, %t500
  br i1 %t501, label %L441, label %L442, !prof !0
L441:
  %t502 = ptrtoint ptr @__exc.constraint_error to i64
  %t503 = inttoptr i64 %t502 to ptr
  store ptr %t503, ptr @__current_exception  ; slice bound outside array
  %t504 = load ptr, ptr @__pending_detail
  store ptr %t504, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L442:
  %t505 = sub i32 %t488, %a1.first.481  ; slice offset from base
  %slice.data.506 = getelementptr inbounds i8, ptr %a.data.478, i32 %t505  ; &A (slice'FIRST)
  %a1.first.addr.508 = getelementptr inbounds i32, ptr %a.bounds.slot.507, i32 0
  store i32 %t488, ptr %a1.first.addr.508
  %a1.last.addr.509 = getelementptr inbounds i32, ptr %a.bounds.slot.507, i32 1
  store i32 %t492, ptr %a1.last.addr.509
  %fat.data.510 = insertvalue {ptr, ptr} undef, ptr %slice.data.506, 0
  %fat.511 = insertvalue {ptr, ptr} %fat.data.510, ptr %a.bounds.slot.507, 1
  store {ptr, ptr} %fat.511, ptr %t512
  %t515 = load i32, ptr %last_s12380
  store i32 %t515, ptr %t514  ; copy-in
  %t518 = load i8, ptr %fits_s12381
  store i8 %t518, ptr %t517  ; copy-in
  %t519 = load i32, ptr %padding_s12382
  invoke void @sparrow__gzip__compress_s3769884093(ptr %t435, {ptr, ptr} %fat.470, ptr %t512, ptr %t514, ptr %t517, i32 %t519)
          to label %L443 unwind label %L399
L443:
  %t520 = load i32, ptr %t514  ; copy-out
  %t523 = icmp sge i32 %t520, 0
  %t524 = icmp sle i32 %t520, 2147483647
  %t525 = and i1 %t523, %t524
  br i1 %t525, label %L445, label %L444, !prof !1
L444:
  %t526 = ptrtoint ptr @__exc.constraint_error to i64
  %t527 = inttoptr i64 %t526 to ptr
  store ptr %t527, ptr @__current_exception  ; bound check
  %t528 = load ptr, ptr @__pending_detail
  store ptr %t528, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L445:
  store i32 %t520, ptr %last_s12380  ; OUT param copy-back
  %t529 = load i8, ptr %t517  ; copy-out
  %t532 = sext i8 %t529 to i32
  %t533 = icmp sge i32 %t532, 0
  %t534 = icmp sle i32 %t532, 1
  %t535 = and i1 %t533, %t534
  br i1 %t535, label %L447, label %L446, !prof !1
L446:
  %t536 = ptrtoint ptr @__exc.constraint_error to i64
  %t537 = inttoptr i64 %t536 to ptr
  store ptr %t537, ptr @__current_exception  ; bound check
  %t538 = load ptr, ptr @__pending_detail
  store ptr %t538, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L447:
  store i8 %t529, ptr %fits_s12381  ; OUT param copy-back
  ; [sparrow-http-compression.adb:200:10]
  ; IF statement
  ; -- evaluate condition
  %t539 = load i8, ptr %fits_s12381
  %t540 = icmp ne i8 %t539, 0
  br i1 %t540, label %L449, label %L450  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L449:
  ; [sparrow-http-compression.adb:201:13]
  ; CALL Clear
  ; apply Clear (procedure)
  %t542 = getelementptr i8, ptr %response_s12376, i64 23  ; field
  invoke void @sparrow__buffers__clear_s2642611327(ptr %t542)
          to label %L451 unwind label %L399
L451:
  ; [sparrow-http-compression.adb:202:13]
  ; CALL Append
  ; apply Append (procedure)
  %t544 = getelementptr i8, ptr %response_s12376, i64 23  ; field
  %t545 = load ptr, ptr %item_s12379
  %t546 = icmp eq ptr %t545, null
  br i1 %t546, label %L452, label %L453, !prof !0
L452:
  %t547 = ptrtoint ptr @__exc.constraint_error to i64
  %t548 = inttoptr i64 %t547 to ptr
  store ptr %t548, ptr @__current_exception  ; access check (null dereference)
  %t549 = load ptr, ptr @__pending_detail
  store ptr %t549, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L453:
  %t550 = getelementptr i8, ptr %t545, i64 262144  ; field
  %t551 = load {ptr, ptr}, ptr %t550  ; .Output
  %a.data.552 = extractvalue {ptr, ptr} %t551, 0
  %a.bounds.553 = extractvalue {ptr, ptr} %t551, 1
  %a1.first.addr.554 = getelementptr inbounds i32, ptr %a.bounds.553, i32 0
  %a1.first.555 = load i32, ptr %a1.first.addr.554
  %a1.last.addr.556 = getelementptr inbounds i32, ptr %a.bounds.553, i32 1
  %a1.last.557 = load i32, ptr %a1.last.addr.556
  %t558 = icmp eq ptr %a.data.552, null
  br i1 %t558, label %L454, label %L455, !prof !0
L454:
  %t559 = ptrtoint ptr @__exc.constraint_error to i64
  %t560 = inttoptr i64 %t559 to ptr
  store ptr %t560, ptr @__current_exception  ; access check (null dereference)
  %t561 = load ptr, ptr @__pending_detail
  store ptr %t561, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L455:
  %t562 = add i32 0, 1
  %t563 = load i32, ptr %last_s12380
  %t564 = icmp slt i32 %t562, %a1.first.555
  %t565 = icmp sgt i32 %t562, %a1.last.557
  %t566 = or i1 %t564, %t565
  %t567 = icmp slt i32 %t563, %a1.first.555
  %t568 = or i1 %t566, %t567
  %t569 = icmp sgt i32 %t563, %a1.last.557
  %t570 = or i1 %t568, %t569
  %t571 = icmp sle i32 %t562, %t563
  %t572 = and i1 %t570, %t571
  br i1 %t572, label %L456, label %L457, !prof !0
L456:
  %t573 = ptrtoint ptr @__exc.constraint_error to i64
  %t574 = inttoptr i64 %t573 to ptr
  store ptr %t574, ptr @__current_exception  ; slice bound outside array
  %t575 = load ptr, ptr @__pending_detail
  store ptr %t575, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L457:
  %t576 = sub i32 %t562, %a1.first.555
  %slice.data.577 = getelementptr inbounds [1 x i8], ptr %a.data.552, i32 %t576  ; &A (slice'FIRST)
  %a1.first.addr.579 = getelementptr inbounds i32, ptr %a.bounds.slot.578, i32 0
  store i32 %t562, ptr %a1.first.addr.579
  %a1.last.addr.580 = getelementptr inbounds i32, ptr %a.bounds.slot.578, i32 1
  store i32 %t563, ptr %a1.last.addr.580
  %fat.data.581 = insertvalue {ptr, ptr} undef, ptr %slice.data.577, 0
  %fat.582 = insertvalue {ptr, ptr} %fat.data.581, ptr %a.bounds.slot.578, 1
  invoke void @sparrow__buffers__append_s3228682939(ptr %t544, {ptr, ptr} %fat.582)
          to label %L458 unwind label %L399
L458:
  ; [sparrow-http-compression.adb:203:13]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t584 = getelementptr [16 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.585 = insertvalue {ptr, ptr} undef, ptr %t584, 0
  %fat.586 = insertvalue {ptr, ptr} %fat.data.585, ptr @.bnd32, 1
  %t587 = getelementptr [4 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.588 = insertvalue {ptr, ptr} undef, ptr %t587, 0
  %fat.589 = insertvalue {ptr, ptr} %fat.data.588, ptr @.bnd33, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12376, {ptr, ptr} %fat.586, {ptr, ptr} %fat.589)
          to label %L459 unwind label %L399
L459:
  ; [sparrow-http-compression.adb:204:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.591 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.591, ptr %ss.mark.590
  ; [sparrow-http-compression.adb:205:16]
  ; CONST Tag : {ptr, ptr}
  ; apply Header (function)
  %t593 = getelementptr [4 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.594 = insertvalue {ptr, ptr} undef, ptr %t593, 0
  %fat.595 = insertvalue {ptr, ptr} %fat.data.594, ptr @.bnd34, 1
  %t596 = invoke {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr %response_s12376, {ptr, ptr} %fat.595)
          to label %L460 unwind label %L399
L460:
  store {ptr, ptr} %t596, ptr %tag_s12383  ; the object IS the result
  ; [sparrow-http-compression.adb:207:16]
  ; IF statement
  ; -- evaluate condition
  %t598 = load {ptr, ptr}, ptr %tag_s12383
  %a.bounds.599 = extractvalue {ptr, ptr} %t598, 1
  %a1.first.addr.600 = getelementptr inbounds i32, ptr %a.bounds.599, i32 0
  %a1.first.601 = load i32, ptr %a1.first.addr.600
  %a1.last.addr.602 = getelementptr inbounds i32, ptr %a.bounds.599, i32 1
  %a1.last.603 = load i32, ptr %a1.last.addr.602
  %t604 = sext i32 %a1.first.601 to i64
  %t605 = sext i32 %a1.last.603 to i64
  %t606 = sub i64 %t605, %t604
  %t607 = add i64 %t606, 1
  %t608 = icmp sgt i64 %t604, %t605
  %t609 = select i1 %t608, i64 0, i64 %t607
  %t610 = add i32 0, 0
  %t612 = sext i32 %t610 to i64
  %t611 = icmp sgt i64 %t609, %t612
  %t613 = zext i1 %t611 to i8
  %t614 = icmp ne i8 %t613, 0
  br label %Landthen_check464
Landthen_check464:
  br i1 %t614, label %Landthen_right462, label %Landthen_done463
Landthen_right462:
  ; apply Tag (symbol)
  %t615 = load {ptr, ptr}, ptr %tag_s12383
  %a.data.616 = extractvalue {ptr, ptr} %t615, 0
  %a.bounds.617 = extractvalue {ptr, ptr} %t615, 1
  %a1.first.addr.618 = getelementptr inbounds i32, ptr %a.bounds.617, i32 0
  %a1.first.619 = load i32, ptr %a1.first.addr.618
  %a1.last.addr.620 = getelementptr inbounds i32, ptr %a.bounds.617, i32 1
  %a1.last.621 = load i32, ptr %a1.last.addr.620
  %t623 = load {ptr, ptr}, ptr %tag_s12383
  %a.bounds.624 = extractvalue {ptr, ptr} %t623, 1
  %a1.first.addr.625 = getelementptr inbounds i32, ptr %a.bounds.624, i32 0
  %a1.first.626 = load i32, ptr %a1.first.addr.625
  %a.last = sext i32 %a1.first.626 to i64
  %t628 = sext i32 %a1.first.619 to i64
  %t629 = sext i32 %a1.last.621 to i64
  %index.offset = sub i64 %a.last, %t628  ; index - first
  %t631 = sub i64 %t629, %t628
  %t632 = add i64 %t631, 1
  %t633 = icmp slt i64 %t632, 1
  %index.room = select i1 %t633, i64 0, i64 %t632  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L465, label %L466, !prof !0
L465:
  %t636 = ptrtoint ptr @__exc.constraint_error to i64
  %t637 = inttoptr i64 %t636 to ptr
  store ptr %t637, ptr @__current_exception  ; index check failed
  %t638 = load ptr, ptr @__pending_detail
  store ptr %t638, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L466:
  %t639 = sext i32 %a1.first.626 to i64
  %t640 = sext i32 %a1.first.619 to i64
  %elt.offset = sub nsw i64 %t639, %t640  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.616, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t644 = add i8 0, 34
  %t645 = icmp eq i8 %a.elt, %t644
  %t646 = zext i1 %t645 to i8
  %t647 = icmp ne i8 %t646, 0
  br label %Landthen_merge467
Landthen_merge467:
  br label %Landthen_done463
Landthen_done463:
  %t648 = phi i1 [ false, %Landthen_check464 ], [ %t647, %Landthen_merge467 ]
  %t649 = zext i1 %t648 to i8
  %t650 = icmp ne i8 %t649, 0
  br i1 %t650, label %L468, label %L469  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L468:
  ; [sparrow-http-compression.adb:208:19]
  ; CALL Remove_Header
  ; apply Remove_Header (procedure)
  %t652 = getelementptr [4 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.653 = insertvalue {ptr, ptr} undef, ptr %t652, 0
  %fat.654 = insertvalue {ptr, ptr} %fat.data.653, ptr @.bnd35, 1
  invoke void @sparrow__http__responses__remove_header_s2600652651(ptr %response_s12376, {ptr, ptr} %fat.654)
          to label %L470 unwind label %L399
L470:
  ; [sparrow-http-compression.adb:209:19]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t656 = getelementptr [4 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.657 = insertvalue {ptr, ptr} undef, ptr %t656, 0
  %fat.658 = insertvalue {ptr, ptr} %fat.data.657, ptr @.bnd36, 1
  %t659 = getelementptr [2 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.660 = insertvalue {ptr, ptr} undef, ptr %t659, 0
  %fat.661 = insertvalue {ptr, ptr} %fat.data.660, ptr @.bnd37, 1
  %t662 = load {ptr, ptr}, ptr %tag_s12383
  %a.bounds.663 = extractvalue {ptr, ptr} %fat.661, 1
  %a1.first.addr.664 = getelementptr inbounds i32, ptr %a.bounds.663, i32 0
  %a1.first.665 = load i32, ptr %a1.first.addr.664
  %a1.last.addr.666 = getelementptr inbounds i32, ptr %a.bounds.663, i32 1
  %a1.last.667 = load i32, ptr %a1.last.addr.666
  %a.data.668 = extractvalue {ptr, ptr} %fat.661, 0
  %a.bounds.669 = extractvalue {ptr, ptr} %t662, 1
  %a1.first.addr.670 = getelementptr inbounds i32, ptr %a.bounds.669, i32 0
  %a1.first.671 = load i32, ptr %a1.first.addr.670
  %a1.last.addr.672 = getelementptr inbounds i32, ptr %a.bounds.669, i32 1
  %a1.last.673 = load i32, ptr %a1.last.addr.672
  %a.data.674 = extractvalue {ptr, ptr} %t662, 0
  %t675 = sext i32 %a1.first.665 to i64
  %t676 = sext i32 %a1.last.667 to i64
  %t677 = sub i64 %t676, %t675
  %t678 = add i64 %t677, 1
  %t679 = icmp sgt i64 %t675, %t676
  %t680 = select i1 %t679, i64 0, i64 %t678
  %t681 = sext i32 %a1.first.671 to i64
  %t682 = sext i32 %a1.last.673 to i64
  %t683 = sub i64 %t682, %t681
  %t684 = add i64 %t683, 1
  %t685 = icmp sgt i64 %t681, %t682
  %t686 = select i1 %t685, i64 0, i64 %t684
  %t687 = add i64 %t680, %t686
  %t688 = icmp eq i64 %t680, 0
  %t689 = select i1 %t688, i32 %a1.first.671, i32 %a1.first.665  ; result low (null-left → right's low)
  %t690 = sext i32 %t689 to i64
  %t691 = add i64 %t690, %t687
  %t692 = sub i64 %t691, 1  ; low + total_len - 1
  %t693 = sext i32 %a1.last.673 to i64
  %t694 = select i1 %t688, i64 %t693, i64 %t692  ; result high (null-left → right's high)
  %t695 = icmp ne i64 %t687, 0
  %t697 = sext i32 2147483647 to i64
  %t698 = icmp sgt i64 %t694, %t697
  %t699 = and i1 %t698, %t695  ; upper-bound check (non-null result)
  br i1 %t699, label %L471, label %L472, !prof !0
L471:
  %t700 = ptrtoint ptr @__exc.constraint_error to i64
  %t701 = inttoptr i64 %t700 to ptr
  store ptr %t701, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t702 = load ptr, ptr @__pending_detail
  store ptr %t702, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L398
L472:
  %a.block.bytes.703 = add i64 %t687, 8  ; bounds and elements together
  %a.bounds.704 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.703)
          to label %L473 unwind label %L399
L473:
  %a.data.705 = getelementptr i8, ptr %a.bounds.704, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.705, ptr %a.data.668, i64 %t680, i1 false)
  %t706 = getelementptr i8, ptr %a.data.705, i64 %t680
  call void @llvm.memcpy.p0.p0.i64(ptr %t706, ptr %a.data.674, i64 %t686, i1 false)
  %t707 = trunc i64 %t694 to i32
  %a1.first.addr.708 = getelementptr inbounds i32, ptr %a.bounds.704, i32 0
  store i32 %t689, ptr %a1.first.addr.708
  %a1.last.addr.709 = getelementptr inbounds i32, ptr %a.bounds.704, i32 1
  store i32 %t707, ptr %a1.last.addr.709
  %fat.data.710 = insertvalue {ptr, ptr} undef, ptr %a.data.705, 0
  %fat.711 = insertvalue {ptr, ptr} %fat.data.710, ptr %a.bounds.704, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s12376, {ptr, ptr} %fat.658, {ptr, ptr} %fat.711)
          to label %L474 unwind label %L399
L474:
  br label %L461
L469:
  br label %L461
  ; -- END IF
L461:
  %ss.mark.held.712 = load { ptr, i64, i64 }, ptr %ss.mark.590
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.712)  ; secondary stack master left
  br label %L448
L450:
  br label %L448
  ; -- END IF
L448:
  ; [sparrow-http-compression.adb:213:10]
  ; CALL Give
  ; apply Give (procedure)
  %t715 = load ptr, ptr %item_s12379
  store ptr %t715, ptr %t714  ; copy-in
  invoke void @sparrow__http__compression__pool__give_s3610405012(ptr %t714)
          to label %L475 unwind label %L399
L475:
  %t716 = load ptr, ptr %t714  ; copy-out
  store ptr %t716, ptr %item_s12379  ; OUT param copy-back
  ; -- normal exit: leave the protected frame
  br label %L395
L399:
  %t717 = landingpad { ptr, i32 }
          cleanup
  br label %L398
L397:
  ; -- EXCEPTION handler entry (L397)
  %t718 = call i64 @__ada_current_exception()
  %t719 = ptrtoint ptr @__exc.abort to i64
  %t720 = icmp eq i64 %t718, %t719
  br i1 %t720, label %L476, label %L477, !prof !0
L477:
  call void @__ada_occurrence_capture(ptr %t721)  ; the occurrence this handler handles
  ; [sparrow-http-compression.adb:216:13]
  ; CALL Discard
  ; apply Discard (procedure)
  %t724 = load ptr, ptr %item_s12379
  store ptr %t724, ptr %t723  ; copy-in
  call void @sparrow__http__compression__pool__discard_s3610405012(ptr %t723)
  %t725 = load ptr, ptr %t723  ; copy-out
  store ptr %t725, ptr %item_s12379  ; OUT param copy-back
  ; [sparrow-http-compression.adb:217:13]
  call void @__ada_reraise_occurrence(ptr %t721)  ; the occurrence its handler handles
  unreachable
L476:
  call void @__ada_reraise()
  unreachable
L395:
  %ss.mark.held.726 = load { ptr, i64, i64 }, ptr %ss.mark.313
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.726)  ; secondary stack master left
  %ss.mark.held.727 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.727)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__http__compression___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__compression__accepts_gzip_s3862502820.elab  ; Accepts_Gzip body elaborated
  store i1 true, ptr @sparrow__http__compression__compressible_s3862502820.elab  ; Compressible body elaborated
  store i1 true, ptr @sparrow__http__compression__apply_s2983952399.elab  ; Apply body elaborated
  store i1 true, ptr @sparrow__http__compression.elab  ; Compression body elaborated
  ret void
}


; String constants
@sparrow__http__compression.elab = linkonce_odr global i1 false
@sparrow__http__compression__accepts_gzip_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__compression__compressible_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__compression__apply_s2983952399.elab = linkonce_odr global i1 false
@sparrow__http__compression__lower_s3252237061.elab = linkonce_odr global i1 false
@sparrow__http__compression__trim_s3701258035.elab = linkonce_odr global i1 false
@sparrow__http__compression__is_zero_s3862502820.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [4 x i8] c"gzip", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [6 x i8] c"x-gzip", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@named_s12367.elab = linkonce_odr global i1 false
@ends_with_s12369.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [5 x i8] c"text/", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [17 x i8] c"text/event-stream", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [16 x i8] c"application/json", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [22 x i8] c"application/javascript", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [24 x i8] c"application/x-javascript", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [15 x i8] c"application/xml", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [16 x i8] c"application/wasm", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [13 x i8] c"image/svg+xml", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [12 x i8] c"image/x-icon", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [8 x i8] c"font/ttf", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [8 x i8] c"font/otf", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [5 x i8] c"+json", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [4 x i8] c"+xml", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__http__compression__contains_folded_s3429916118.elab = linkonce_odr global i1 false
@.str17 = private unnamed_addr constant [12 x i8] c"Content-Type", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [16 x i8] c"Content-Encoding", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [13 x i8] c"Cache-Control", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [12 x i8] c"no-transform", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [4 x i8] c"Vary", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [4 x i8] c"Vary", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [15 x i8] c"Accept-Encoding", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [15 x i8] c"accept-encoding", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [4 x i8] c"Vary", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [4 x i8] c"Vary", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [17 x i8] c", Accept-Encoding", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [15 x i8] c"Accept-Encoding", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@__ada_pool.sparrow__buffers__ptr_str = linkonce_odr global { [64 x ptr], ptr, ptr, ptr, i64, i32, i32, i64, i64, ptr } zeroinitializer  ; collection of sparrow__buffers__ptr_str
@.str32 = private unnamed_addr constant [16 x i8] c"Content-Encoding", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [4 x i8] c"gzip", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [4 x i8] c"ETag", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [2 x i8] c"W/", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1019, label %L1018, !prof !1  ; stack extent probe
L1018:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1019
L1019:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1021, label %L1020, !prof !1
L1020:
  br label %L1022
L1022:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1021:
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
declare {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr nonnull readonly dereferenceable(51), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__set_header_s3016099915(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__http__responses__remove_header_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
