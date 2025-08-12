interface fifo_if #(parameter data_width=8) (
    input logic wr_clk,
    input logic rd_clk
);
    //OUT input
    logic [data_width-1:0] data_in;
    logic wr_rst,rd_rst;
    logic wr_en, rd_en;

    //out output
    logic[data_width-1:0]data_out;
    logic full, empty;

    modport Tb(
    input full, empty, data_out,
     output wr_rst, rd_rst, wr_en, rd_en, data in,
    input wr_clk,rd_clk
);
endinterface
class transaction;

//data to write or captured from read
rand bit[7:0] data;
//control flag
rand bit wr_en;
rand bit rd_en;
//expected output (used in scoreboard)
bit[7:0] expected_data;

//constructor (for default value)
function new(;
data=8'hoo;
wr_en=0;
rd_en=0;
expected_data=8'hoo;
endfunction

// Display
function void display(string tag = "");
Sdisplay("[%0s] TX: wr_en = %0b, rd_en = %0b, data = 0x%0h, expected = 0x%0h", tag, wr_en, rd_en, data,
expected_data);
endfunction

//clone the tansaction (used in monitor)
function transaction copy(;
transaction t=new();
t.data=this.data;
t.wr_en=this.wr_en;
t.rd_en=this.rd_en;
t. expected_data=this. expected_data;
return t;
endfunction

//compare actual and expected (used in scoreboard)
function bit compare(transaction t);
return(this.data == t.data);
endfunction
endclass
class generator;

//mode selection: 0= user-defined, 1=random
bit random_mode;
//user-defined transaction queue
transaction user_queue[$];
//mailbox to send transaction to driver
mailbox gen2drv;
//number of random transaction(for random mode)
int num_transaction =10;
//constructor
function new(mailbox genzdrv);
this.gen2drv=gen2drv;
this.random_mode=1; //defalut to random mode
endfunction

//task to add user-defined transaction
task add_user_transaction(transaction tr);
user_queue. push_back(tr);
endtask

// main run method
task run();
    transaction tr;
    if(random_mode) begin
    $display("[Gen] running random mode");
    repeat(num_transaction) begin
    tr=new();
    assert(tr.randomize() with{
    (wr_en | | rd_en); // atleast one enable must be set

    tr.display("GEN");
    genzdrv.put(tr);
    end
    end else begin
    $display("[GEN] Running in user-defined mode");
    foreach(user_queue[i]) begin
    user_queue[i].display("GEN");
    gen2drv.put(user_queue[i]);
    end
    end
    endtask
endclass

class driver;
    virtual fifo_if vif;
    mailbox gen2drv;

    //constructor
    function new(virtual fifo_if vif, mailbox gen2drv);
    this.vif = vif;
    this.gen2drv = gen2drv;
    endfunction
    task run();
    transaction tr;

    forever begin
        genzdrv.get(tr);
        //WRITE OPERATION
        if (tr.wr_en) begin
        @(posedge vif.wr_clk);
        if (!vif.full && !vif.wr_rst) begin
        vif.wr_en <= 1;
        vif.data_in <= tr.data;
        @(posedge vif.wr_clk);
        vif.wr_en <= 0;
        $display("[DRV] write:data=%0d @ %0t", tr.data, $time);
        end else begin
        $display("[DRV] Write skipped: FULL or RESET @ %0t", $time);
        end
    
    end
    //- READ OPERATION
    if (tr.rd_en) begin
    // Delay read if FIFO needs time to update 'empty' flag
    repeat (3) @(posedge vif.rd_clk);
    if (!vif.empty && !vif.rd_rst) begin
    vif.rd_en <= 1;
    @(posedge vif.rd_clk);
    vif.rd_en <= 0;
    $display("[DRV] Read triggered @ %0t", $time);
    end else begin
    $display("[DRV] Read skipped: EMPTY or RESET @ 0t",$time);

    end
    end
    end
    endtask
    endclass
class monitor #(parameter data_width = 8);
    virtual fifo_if.Tb vif;
    mailbox mon25cb;

    //constructor
    function new(virtual fifo_if.Tb vif, mailbox mon2scb);
    this.vif = vif;
    this.mon25cb = mon2scb;
    endfunction

    task run();
    fork
    monitor_write();
    monitor_read();
    join
    endtask

//Task for capturing WRITE
task monitor_write();
transaction tr;
forever begin
@(posedge vif.wr_clk);
if (vif.wr_en && !vif.full) begin
tr = new();
tr.wr_en = 1;
tr.data = vif.data_in;
mon2scb. put(tr.copy());
Sdisplay("[MON] Captured WRITE: data = %0d", tr.data);
end
end
endtask

// Task for capturing READ
task monitor_read();
transaction tr;
forever begin
@(posedge vif.rd_clk);
if (vif.rd_en && !vif.empty) begin
@(posedge vif.rd_clk);
tr = new();
tr.rd_en = 1;
tr.data = vif.data_out;
mon2scb.put(tr.copy());
$display("[MON] Captured READ: data = %0d", tr.data);
end
end
endtask

endclass

class scoreboard #(parameter data_width =8);

//queue to hold expected values written to fifo
bit[data_width-1:0] expected_q[$];
mailbox mon2scb; //mailbox to receive monitered transaction
virtual fifo_if vif;

//constructor
function new(mailbox mon2scb, virtual fifo_if vif);
this.mon2scb=mon2scb;
this.vif=vif;
endfunction

//main run task
task run();
transaction tr;
forever begin
mon2scb.get(tr);

//write operation:save data to expected queue
if(tr.wr_en && !tr.rd_en) begin
expected_q.push_back(tr.data);
$display("[scb] write:expectd_q <= %od", tr.data);
end
//read operation: compare with expected
else if(tr.rd_en && !tr.wr_en) begin
if(expected_q.size()>0) begin
bit[data_width-1:0] expected_val=expected_q.pop_front();
if(tr.data !== expected_val) begin
$display("[scb][fail] read mismatched! Expected: %0d, got
0d", expected_val,tr.data);
end else begin
$display("[scb][pass] Read matched := %od",tr.data);
end
end else begin
$display("[scb][warn] underflow: read occured with no
expected value");
end
end
end
endtask
endclass
