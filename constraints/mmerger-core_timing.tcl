# NOTE NOTE NOTE: we ASSUME that the flag_sync modules and
# async_register modules get covered by the main design.

# Protect everything in a namespace.
namespace eval MMergerCore {
    namespace export init
    
    proc set_cc_paths { srcClk dstClk ctlist } {
	if {$srcClk eq ""} {
	    puts "set_cc_paths: No source clock: returning."
	    return
	}
	if {$dstClk eq ""} {
	    puts "set_cc_paths: No destination clock: returning."
	    return
	}
	array set ctypes $ctlist
	set srcType $ctypes($srcClk)
	set dstType $ctypes($dstClk)
	set maxTime [get_property PERIOD $srcClk]
	set srcRegs [get_cells -hier -filter "CUSTOM_CC_SRC == $srcType"]
	set dstRegs [get_cells -hier -filter "CUSTOM_CC_DST == $dstType"]
	if {[llength $srcRegs] == 0} {
	    puts "set_cc_paths: No registers flagged with CUSTOM_CC_SRC $srcType: returning."
	    return
	}
	if {[llength $dstRegs] == 0} {
	    puts "set_cc_paths: No registers flagged with CUSTOM_CC_DST $dstType: returning."
	    return
	}
	set_max_delay -datapath_only -from $srcRegs -to $dstRegs $maxTime
    }

    proc set_gray_paths { srcClk dstClk ctlist } {
	if {$srcClk eq ""} {
	    puts "set_gray_paths: No source clock: returning."
	    return
	}
	if {$dstClk eq ""} {
	    puts "set_gray_paths: No destination clock: returning."
	    return
	}
	array set ctypes $ctlist
	set srcType $ctypes($srcClk)
	set dstType $ctypes($dstClk)
	set maxTime [get_property PERIOD $srcClk]
	set maxSkew [expr min([get_property PERIOD $srcClk], [get_property PERIOD $dstClk])]
	set srcRegs [get_cells -hier -filter "CUSTOM_GRAY_SRC == $srcType"]
	set dstRegs [get_cells -hier -filter "CUSTOM_GRAY_DST == $dstType"]
	if {[llength $srcRegs] == 0} {
	    puts "set_gray_paths: No registers flagged with CUSTOM_GRAY_SRC $srcType: returning."
	    return
	}
	if {[llength $dstRegs] == 0} {
	    puts "set_gray_paths: No registers flagged with CUSTOM_GRAY_DST $dstType: returning."
	    return
	}
	set_max_delay -datapath_only -from $srcRegs -to $dstRegs $maxTime
	set_bus_skew -from $srcRegs -to $dstRegs $maxSkew
    }

    proc set_ignore_paths { srcClk dstClk ctlist } {
	if {$srcClk eq ""} {
	    puts "set_ignore_paths: No source clock: returning."
	    return
	}
	if {$dstClk eq ""} {
	    puts "set_ignore_paths: No destination clock: returning."
	    return
	}
	array set ctypes $ctlist
	set srcType $ctypes($srcClk)
	set dstType $ctypes($dstClk)
	set srcRegs [get_cells -hier -filter "CUSTOM_IGN_SRC == $srcType"]
	set dstRegs [get_cells -hier -filter "CUSTOM_IGN_DST == $dstType"]
	if {[llength $srcRegs] == 0} {
	    puts "set_ignore_paths: No registers flagged with CUSTOM_IGN_SRC $srcType: returning."
	    return
	}
	if {[llength $dstRegs] == 0} {
	    puts "set_ignore_paths: No registers flagged with CUSTOM_IGN_DST $dstType: returning."
	    return
	}
	set_false_path -from $srcRegs -to $dstRegs
    }    

    proc aurora_timing { corename } {
        # First pick up the Aurora CDCs that don't get covered because we
        # stripped things. We're going to actually do this correctly.

        # These are the *purely internal* Aurora timings.
        # Ones that occur due to outside stuff are handled outside this.

        # Internally, the Aurora cells use cdc_from_reg/cdc_to_reg
        # as CDC targets in the synchronizers. Because we can't do this
        # scoped to the actual cells automatically, we have to loop through them
        # (which is technically what they're doing anyway)
        set auroraFromCells_re "NAME =~ $corename/u_aurora/*cdc_from_reg*"
        set auroraFromCells [ get_cells -hier -filter $auroraFromCells_re ]
        foreach fromCell $auroraFromCells {
           set base [join [lreplace [split $fromCell /] end end] /]
           set toCell_re "NAME =~ $base/*cdc_to_reg*"
           set toCell [ get_cells -hier -filter $toCell_re ]
           set fromClock [get_clocks -of_objects $fromCell]
           set fromClock_period [get_property PERIOD $fromClock]
           puts "$fromCell -> $toCell $fromClock_period"
           set_max_delay -datapath_only -from $fromCell -to $toCell $fromClock_period
        }
        # grab both rxactive and txactive and cheese it
        set xactive_src_re "NAME =~ $corename/u_aurora/*x_active_in_reg[0]"
        set xactive_src [ get_cells -hier -filter $xactive_src_re ]    	
        set xactive_cells_re "NAME =~ $corename/u_aurora/*bit_synchronizer*x_active_inst*meta_reg*"
        set xactive_dst [ get_cells -hier -filter $xactive_cells_re ]    
        set_max_delay -datapath_only -from $xactive_src -to $xactive_dst 10.00
    
        # cheese the resetdone stuff since it comes from the GTs
        set resetdone_cells_re "NAME =~ $corename/u_aurora/*bit_synchronizer*resetdone_inst*meta_reg*"
        set resetdone_cells [ get_cells -hier -filter $resetdone_cells_re ]
        set aurora_gt_re "NAME =~ $corename/u_aurora/*CHANNEL_PRIM_INST"
        set aurora_gt [ get_cells -hier -filter $aurora_gt_re ]
        set_max_delay -datapath_only -from $aurora_gt -to $resetdone_cells 10.00
    
        # more reset crap
        set txdone_cells_re "NAME =~ $corename/u_aurora/*gtwiz_reset_tx_done_int_reg"
        set txdone_cells [ get_cells -hier -filter $txdone_cells_re ]
        set txrstin_re "NAME =~ $corename/u_aurora/*/*tx_done_inst/rst_in_*_reg"
        set txrstin [ get_cells -hier -filter $txrstin_re ]
        set_max_delay -datapath_only -from $txdone_cells -to $txrstin 10.00
        
        set rxdone_cells_re "NAME =~ $corename/u_aurora/*gtwiz_reset_rx_done_int_reg"
        set rxdone_cells [ get_cells -hier -filter $rxdone_cells_re ]
        set rxrstin_re "NAME =~ $corename/u_aurora/*/*rx_done_inst/rst_in_*_reg"
        set rxrstin [ get_cells -hier -filter $rxrstin_re ]
        set_max_delay -datapath_only -from $rxdone_cells -to $rxrstin 10.00    
    }
    
    proc init { } {
	
	# We find the core by searching for MMRG as the identifier.
	# If we add a second one we'll need to search for either/or.
	# We'll end up getting a list, and then we need to split them
	# by / and find the shortest one.
	
	set identcells [get_cells -hier -filter { IDENT == "MMRG" }]
	set corename ""
	set minCount Inf
	foreach elem $identcells {
	    set count [llength [split $elem "/"]]
	    if {$count < $minCount} {
		set minCount $count
		set corename $elem
	    }
	}

	puts "mmerger-core: identified core name as $corename"

    # do the base aurora timing
    aurora_timing $corename

    # I don't think get_nets works with stringy type things like this.
    # So do a search instead.
    set initclk_re "NAME =~ $corename/init_clk"
	set initclk [get_clocks -of_objects [get_nets -hier -filter $initclk_re ]]
	set clktypes($initclk) INITCLK

	set xilclk_re "NAME =~ $corename/xilclk"
	set xilclk [get_clocks -of_objects [get_nets -hier -filter $xilclk_re ]]
	set clktypes($xilclk) XILCLK

    set aurclk_re "NAME =~ $corename/u_aurora/LANE[0].u_cc_flowctrl_count/reg_clkA_reg[0]"
	set aurclk [get_clocks -of_objects [get_cells -hier -filter $aurclk_re ]]
	set clktypes($aurclk) AURCLK
	
	set aclk_re "NAME =~ $corename/aclk"
	set aclk [get_clocks -of_objects [get_nets -hier -filter $aclk_re ]]
	set clktypes($aclk) ACLK

    set bufrefclk_re "NAME =~ $corename/u_aurora/gt_refclk_bufg"
	set bufrefclk [get_clocks -of_objects [get_nets -hier -filter $bufrefclk_re ]]
	set clktypes($bufrefclk) BUFREFCLK
	
	set memclk_re "NAME =~ $corename/memclk"
	set memclk [get_clocks -of_objects [get_nets -hier -filter $memclk_re ]]
	set clktypes($memclk) MEMCLK
	
	# We're going to use the magic clock functions, but
	# we need to manually tag some of them because it's awkward to do it
	# internally.
	set dspfilt "NAME =~ $corename/u_aurora/LANE[*].u_vwrap/u_dnpcie_aurora_core/u_core_wrapper/u_reset/u_hp_reset_counter/*u_counter"
	set hp_count_dsps [get_cells -hier -filter $dspfilt]
	foreach dsp $hp_count_dsps {
	    set_property CUSTOM_CC_DST INITCLK $dsp
	}
    set stopfilt "NAME =~ $corename/u_aurora/*/u_stop_counter/*u_counter"
    set stop_count_dsps [get_cells -hier -filter $stopfilt]
    foreach dsp $stop_count_dsps {
        set_property CUSTOM_CC_DST AURCLK $dsp
    }
    set stuckfilt "NAME =~ $corename/u_aurora/*/u_stuck_counter/*u_counter"
    set stuck_count_dsps [get_cells -hier -filter $stuckfilt]
    foreach dsp $stuck_count_dsps {
        set_property CUSTOM_CC_DST AURCLK $dsp
    }    
    set chanup_filt "NAME =~ $corename/u_aurora/LANE[*].u_vwrap/*/CHANNEL_UP_reg"
    set chanup [ get_cells -hier -filter $chanup_filt ]
    foreach cell $chanup {
        set_property CUSTOM_CC_SRC AURCLK $cell
    }
    set resetdone_filt "NAME =~ $corename/u_aurora/LANE[*].u_vwrap/*/*xresetdone_r3_reg"
    set resetdone [ get_cells -hier -filter $resetdone_filt ]
    foreach cell $resetdone {
        set_property CUSTOM_CC_SRC AURCLK $cell
    }
    set laneup_filt "NAME =~ $corename/u_aurora/LANE[*].u_vwrap/*/lane_up_flop_i"
    set laneup [ get_cells -hier -filter $laneup_filt ]
    foreach cell $laneup {
        set_property CUSTOM_CC_SRC AURCLK $cell
    }
    

	# create clocktypes list
	set clktypelist [array get clktypes]
	
	set_cc_paths $aclk $aurclk $clktypelist
	set_cc_paths $aurclk $aclk $clktypelist

    set_cc_paths $initclk $aurclk $clktypelist
    set_cc_paths $aurclk $initclk $clktypelist
	
	set_cc_paths $aurclk $xilclk $clktypelist
	set_cc_paths $xilclk $aurclk $clktypelist
	
	set_cc_paths $xilclk $initclk $clktypelist
    set_cc_paths $initclk $xilclk $clktypelist
        
    set_cc_paths $aclk $memclk $clktypelist
    
    set_cc_paths $aclk $xilclk $clktypelist
    set_cc_paths $xilclk $aclk $clktypelist    
    
    set_cc_paths $bufrefclk $initclk $clktypelist
    set_cc_paths $initclk $bufrefclk $clktypelist
    }
}

MMergerCore::init
