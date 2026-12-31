# Ownership transfer

#cpp #memory

A **unique pointer** has one owner. See [[Object lifetime]] for the scope rules.

## Move a resource

```cpp
// Transfer ownership to the queue
auto task = std::make_unique<Task>("build");
auto queued = std::move(task);
```

| Step | task | queued |
| --- | --- | --- |
| Before move | Owns Task | Undeclared |
| After move | Empty | Owns Task |

> [!tip] Inspect the result
> After the move, `task.get()` returns `nullptr`.

### Verification

- [x] Check the source pointer
- [ ] Confirm the destructor runs once

#### Review notes
Keep the ownership boundary explicit.

##### Further reading
[std::unique_ptr](https://en.cppreference.com/w/cpp/memory/unique_ptr)

###### Reminder
==Moving a pointer== leaves the managed object in place.
