set DESIGN async_fifo


read_libs "../LIB/ "
read_physical -lef " ../LEF/"
# 2) Load RTL
read_hdl -sv "../RTL/async_fifo.sv"
elaborate $DESIGN

# 3) Load constraints
read_sdc "../constraints/async_fifo.sdc"

# 4) Synthesize / optimize

# 5) Xu?t netlist dã synth
write_hdl > ../outputs/async_fifo_m.v

# 6) Xu?t báo cáo QoR (area, timing,...)
report_qor > ../reports/report_async_fifo.rpt

# 7) K?t thúc
quit
