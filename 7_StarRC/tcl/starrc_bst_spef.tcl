* Library and design
BLOCK                       : function_gen

* Extraction
EXTRACTION                  : RC
COUPLE_TO_GROUND            : YES
REDUCTION                   : YES

* Processing
STAR_DIRECTORY              : ./reports_spef/starrc_bst
NETS                        : * 
*MODE                       : 200
SKIP_CELLS                  : * 

*LEF
LEF_FILE	                : ../4_innovus/lef/csm18ic_6lm.lef
TOP_DEF_FILE		        : ../4_innovus/postlayout/function_gen.def

*Netlist
SUMMARY_FILE		        : ./reports_spef/route_dfm_typ.star_sum
NETLIST_FILE                : ./reports_spef/function_gen_bst.spef
NETLIST_FORMAT              : SPEF

*Extraction 
TCAD_GRD_FILE               : /SM01/teaching/bs/digitalic/calibre_file_gb180/tech_updated_20160618/0.18UM_BCDlite_Iso_1.8V_IC5V_6V_10V-30V/PEX-000032/018BCDlite/PEX/StarRCXT/PEX-000032/Rev2/gf180hv30iso_1p6m_1tm_30k_sp_smim_OPTB/gf180hv30iso_1p6m_1tm_30k_sp_smim_OPTB_bst.nxtgrd
MAPPING_FILE                : ./StarRC_mapfile.map
OPERATING_TEMPERATURE       : 125
