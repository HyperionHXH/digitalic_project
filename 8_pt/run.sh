rm -r reports
rm -r log
mkdir reports
mkdir log
pt_shell -f tcl/pt_bst.tcl            |tee -i log/pt_bst.log
pt_shell -f tcl/pt_typ.tcl            |tee -i log/pt_typ.log 
pt_shell -f tcl/pt_wst.tcl            |tee -i log/pt_wst.log

