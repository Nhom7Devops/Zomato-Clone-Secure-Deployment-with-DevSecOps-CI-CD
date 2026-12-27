import React, { useState } from "react";
import "./Accordin.scss";
import {
  KeyboardArrowDown as KeyboardArrowDownIcon,
  KeyboardArrowUp as KeyboardArrowUpIcon,
} from "@mui/icons-material";

const Accordian = ({ question }) => {
  const [open, setOpen] = useState(false);

  return (
    <div className="accordian">
      <div className="accordianContainer" onClick={() => setOpen(!open)}>
        <div className="accordianTitle">
          <h3>{question.title}</h3>
          {open ? <KeyboardArrowUpIcon /> : <KeyboardArrowDownIcon />}
        </div>
        {open && <p>{question.infos}</p>}
      </div>
    </div>
  );
};

export default Accordian;
