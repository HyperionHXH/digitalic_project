rm -r reports_spef
mkdir reports_spef
cd reports_spef
mkdir starrc_bst
mkdir starrc_typ
mkdir starrc_wst
cd ..
StarXtract -clean ./tcl/starrc_bst_spef.tcl
StarXtract -clean ./tcl/starrc_wst_spef.tcl
StarXtract -clean ./tcl/starrc_typ_spef.tcl
