---
name: create-import
description: Extend conversion and record import formats in the Rack API template.
---

# Create Import

Update bin/convert-records and spec/convert.sh. Keep generated chunks below TransferRecordsJob limits and preserve CreateContract validation. Check repeated identifiers, malformed rows, spreadsheet cell lengths, resume after interrupted writes and the private error report.
