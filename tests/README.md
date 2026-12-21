# D4 Test Evidence

Test run: `flutter test`  
Execution date: 21 December 2026  
Result: 8 tests passed.

| Test Case | Input | Expected Result | Actual Result | Pass/Fail |
| --- | --- | --- | --- | --- |
| Login screen | Open application | Login form and Log in button are displayed | Login form and Log in button displayed | Pass |
| Student request flow | Student login, select slot, enter topic, submit | Request is submitted with Pending status | Pending request shown in UI | Pass |
| Double booking | Student B requests slot-1 while Student A has a Pending request | Booking rejected with availability message | Rejected with no second request | Pass |
| Status workflow | Lecturer approves request-1, then marks it completed | Approved transition succeeds and completed is final | Both transitions succeeded; completed slot remains closed | Pass |
| Cancellation/rejection | Cancel Pending request or Reject Pending request | Slot becomes available again | Slot availability released | Pass |
| Invalid login | Unknown email and wrong password | Invalid login feedback | `login()` returned null | Pass |
| Missing topic | Blank booking topic | Topic required message | Topic required message returned | Pass |
| Slot validation | Invalid end time, missing location/link, invalid link | Clear validation error; slot not created | Each invalid input rejected | Pass |
| Request authorization | Wrong student or lecturer attempts status change | Status change rejected | Unauthorized transitions returned false | Pass |

The result is reproducible with:

```powershell
flutter test
flutter analyze
```
