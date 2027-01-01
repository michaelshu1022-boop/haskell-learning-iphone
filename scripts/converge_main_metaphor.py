#!/usr/bin/env python3
"""Converge curriculum metaphors to the single pocket/scarf system.

Reads/writes HaskellLearning/Resources/Data/chapters.json in place.
Does not touch ids, correctIndex, option stems, code sources, or solutions.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

ROOT = Path(__file__).resolve().parents[1]
CHAPTERS = ROOT / "HaskellLearning" / "Resources" / "Data" / "chapters.json"

HOME = {
    "流水线": "higher-order-toolbox-part2",
    "接力": "currying-and-sections",
    "账本": "fold-family-anatomy",
    "模具": "type-parameters",
    "快递": "ch04-pattern-matching",
}

SKIP_KEYS = {
    "id",
    "slug",
    "sectionId",
    "unlockSectionId",
    "correctIndex",
    "options",
}
SKIP_STRING_KEYS = {
    "code",
    "expectedOutput",
    "displayCode",
    "solution",
}


def replace_many(text: str, pairs: List[Tuple[str, str]]) -> str:
    for old, new in pairs:
        if old in text:
            text = text.replace(old, new)
    return text


OUTSIDE: Dict[str, List[Tuple[str, str]]] = {
    "流水线": [
        ("串成一条清爽的流水线", "串成一串清爽的步骤"),
        ("串成一条流水线", "串成一串步骤"),
        ("流水线思维", "组合思维"),
        ("流水线写法", "步骤组合写法"),
        ("流水线神器", "组合工具"),
        ("小流水线", "小步骤链"),
        ("一条小流水线", "一串小步骤"),
        ("串成流水线", "串成步骤链"),
        ("接成一条小流水线", "接成一串小步骤"),
        ("像流水线一样", "一步接一步地"),
        ("像搭流水线一样", "像组合步骤一样"),
        ("读起来像流水线", "读起来像步骤说明"),
        ("工厂流水线", "处理步骤"),
        ("两座**流水线加工站**", "两个常用组合函数"),
        ("流水线加工站", "处理步骤"),
        ("两座流水线加工站", "两个常用组合函数"),
        ("流水线主力", "常用组合"),
        ("经典流水线实战", "经典组合实战"),
        ("按需拉动的流水线", "按需计算的步骤链"),
        ("按需停机的流水线", "按需停机的步骤链"),
        ("丝滑流水线", "顺畅步骤链"),
        ("往流水线里塞", "往步骤链里放"),
        ("整条流水线短路", "整串计算短路"),
        ("整个流水线就立刻收工", "整串计算就立刻结束"),
        ("流水线就立刻收工", "计算就立刻结束"),
        ("逐件加工传送带", "逐个变换"),
        ("流水线", "步骤链"),
        ("加工站", "处理步骤"),
        ("传送带", "逐个处理"),
    ],
    "接力": [
        ("一站一站接力传参", "一次一个参数地传递"),
        ("单参数接力机", "单参数函数"),
        ("接力机器", "单参数函数链"),
        ("纯骰子接力棒", "纯骰子状态传递"),
        ("State 接力机", "State 状态机"),
        ("State 接力更新", "State 依次更新"),
        ("读写接力状态", "读写传递状态"),
        ("接力状态", "传递中的状态"),
        ("接力机", "单参数函数"),
        ("纯函数接力", "纯函数串联"),
        ("(>>=) 接力短路", "(>>=) 串联短路"),
        ("后面的接力全部短路", "后面的步骤全部短路"),
        ("两步接力可以对调", "两步绑定可以对调"),
        ("连续接力怎么分组", "连续绑定怎么分组"),
        ("Kleisli` 接力", "Kleisli` 串联"),
        ("接力有先后", "绑定有先后"),
        ("接力就断了", "状态传递就断了"),
        ("接力传参", "分步传参"),
        ("接力短路", "串联短路"),
        ("接力", "串联"),
    ],
    "账本": [
        ("共享账本", "共享可变状态"),
        ("乱改账本的伙计", "边算边改状态的过程"),
        ("一直在变的账本", "一直在变的累加变量"),
        ("初始账本", "初始累加器"),
        ("起手账本", "起始累加器"),
        ("新账本", "新的累加器"),
        ("每次新账本", "每一步的累加器"),
        ("把账本算成", "把累加器算成"),
        ("账本参数", "累加器参数"),
        ("账本（累加器", "累加器（"),
        ("账本 `acc`", "累加器 `acc`"),
        ("账本明细", "逐步轨迹"),
        ("Writer` 的账本", "Writer` 的日志"),
        ("账本就靠", "累加器就靠"),
        ("账本在左", "累加器在左"),
        ("账本在右", "累加器在右"),
        ("账本放", "累加器放"),
        ("账本坐", "累加器坐"),
        ("左边的账本", "左边的累加器"),
        ("往左边的账本", "往左边的累加器"),
        ("看字母定账本位置", "看字母定累加器位置"),
        ("折叠与账本", "折叠与累加器"),
        ("账本", "累加器"),
    ],
    "模具": [
        ("万能空白模具", "类型参数槽位"),
        ("空白模具", "类型参数槽位"),
        ("万能三维向量模具", "通用三维向量类型"),
        ("双槽模具", "双参数构造器"),
        ("通用模具", "通用模板"),
        ("类型模具", "类型构造器"),
        ("模具说明书", "Kind 说明"),
        ("`data` 模具", "`data` 定义"),
        ("模具", "构造器"),
    ],
    "快递": [
        ("快递分拣流水线", "按形状匹配的规则表"),
        ("快递分拣线", "按形状匹配"),
        ("快递分拣站", "静态检查"),
        ("像看快递面单一样", "像读围巾纹样一样"),
        ("快递面单", "围巾纹样"),
        ("品名标签", "围巾纹样"),
        ("待算快递盒", "未打开的口袋"),
        ("快递盒", "口袋"),
        ("拆快递", "按形状拆开"),
        ("寄快递", "标注类型"),
        ("快递", "按形状传递"),
        ("分拣员", "检查器"),
        ("分拣", "匹配"),
    ],
}

GLOBAL_POCKET = [
    ("贴着封条的“待算快递盒”", "还没打开的口袋"),
    ("待算的快递盒（Thunk）", "还没打开的口袋（Thunk）"),
    ("没拆封的盒子", "还没打开的口袋"),
    ("拆下一个盒子", "打开下一个口袋"),
    ("下一个盒子", "下一个口袋"),
    ("抽纸盒式", "按需打开口袋式"),
    ("无限“抽纸盒”", "按需打开的无限口袋"),
    ("抽纸盒", "按需打开的口袋"),
    ("盒子里写的其实是一句承诺", "口袋里装的其实是一句承诺"),
    ("万能收纳盒", "通用口袋"),
    ("透明的“万能收纳盒”", "不限定内容类型的口袋"),
    ("提前备好盒饭的快餐店", "会先把参数算完再调用"),
    ("都像会先把参数算完再调用：", "会先把参数算完再调用："),
    ("贴了封条的待算包裹", "还没打开的口袋"),
    ("待算包裹", "还没打开的口袋"),
    ("单盒改值", "单口袋改值"),
    ("多独立盒拼接", "多独立口袋拼接"),
    ("Maybe 盒", "Maybe 口袋"),
    ("列表盒", "列表口袋"),
    ("统一样式的盲盒", "统一纹样的口袋"),
    ("成品盒闭包", "已成型值闭包"),
    # Functor / Applicative / Monad packaging → pocket (book-wide)
    ("不拆包装就能直接加工盒内物品的容器协议", "不拆口袋就能直接加工里面东西的容器协议"),
    ("隔着包装盒给里面的东西加工", "隔着口袋给里面的东西加工"),
    ("隔盒加工", "隔口袋加工"),
    ("隔盒算出", "隔口袋算出"),
    ("隔盒加工轻松搞定", "隔口袋加工轻松搞定"),
    ("统一“隔盒加工”接口", "统一“隔口袋加工”接口"),
    ("能直接处理包装盒的升级版工具", "能直接处理口袋的升级版工具"),
    ("可能为空的盲盒", "可能为空的口袋"),
    ("也可能是空盒（Nothing）", "也可能是空口袋（Nothing）"),
    ("空盒（Nothing）", "空口袋（Nothing）"),
    ("批量包裹（列表）", "一排口袋（列表）"),
    ("把盒里的工具和材料凑一起干活", "把口袋里的工具和材料凑一起干活"),
    ("“盒里的工具”拿去加工“另一个盒里的材料”", "“口袋里的工具”拿去加工“另一个口袋里的材料”"),
    ("盒里的工具", "口袋里的工具"),
    ("盒里的材料", "口袋里的材料"),
    ("盒里的值", "口袋里的值"),
    ("加工盒里的值", "加工口袋里的值"),
    ("改单个盒里的值", "改单个口袋里的值"),
    ("改一个盒里的值", "改一个口袋里的值"),
    ("单个盒里的值", "单个口袋里的值"),
    ("对盒里的工具束手无策", "对口袋里的工具束手无策"),
    ("左边的“工具盒”和右边的“材料盒”", "左边的“工具口袋”和右边的“材料口袋”"),
    ("工具盒", "工具口袋"),
    ("材料盒", "材料口袋"),
    ("一排各自装盒的值", "一排各自装进口袋的值"),
    ("先造出盒里的工具", "先造出口袋里的工具"),
    ("选哪个盒子，取决于", "选哪个口袋，取决于"),
    ("偷改包装盒的“假 Functor”", "偷改口袋包装的“假 Functor”"),
    ("偷改包装的“假函子”", "偷改口袋包装的“假函子”"),
    ("单字段包装盒", "单字段包装口袋"),
    ("真的包了一层纸箱", "真的多包了一层口袋"),
    ("掀开外层箱盖", "打开外层口袋"),
    ("一整盒语义清晰的包装器", "一整套语义清晰的包装器"),
    ("return 只管装盒", "return 只管装进口袋"),
    ("return 装盒后", "return 装进口袋后"),
    ("return 老老实实只管装盒", "return 老老实实只管装进口袋"),
    ("“装盒”而非提前退出", "“装进口袋”而非提前退出"),
    ("拆盒取值", "拆口袋取值"),
    ("用 <- 拆盒取值", "用 <- 拆口袋取值"),
    ("拆盒取值用 <-", "拆口袋取值用 <-"),
    ("两盒合一起", "两集合并在一起"),
    ("两盒都有的", "两边都有的"),
    ("从第一盒里剔掉第二盒有的", "从第一个集合里剔掉第二个集合有的"),
    ("把盒里的", "把口袋里的"),
    ("包装盒", "口袋"),
    ("装盒", "装进口袋"),
]

GLOBAL_SCARF = [
    ("像看快递面单一样读懂", "像读围巾纹样一样读懂"),
    ("读懂函数签名（包括一串箭头怎么读）", "读懂函数签名上的围巾纹样（包括一串箭头怎么读）"),
]

WITTY_OPTION_NOTES = [
    (re.compile(r"偷偷改了"), "在内部改了"),
    (re.compile(r"不会偷偷填"), "不会自动填"),
]


def in_home(section_id: Optional[str], family: str) -> bool:
    return bool(section_id) and section_id == HOME[family]


def rewrite_text(text: str, section_id: Optional[str], sober: bool) -> str:
    text = replace_many(text, GLOBAL_POCKET)
    text = replace_many(text, GLOBAL_SCARF)
    for family, pairs in OUTSIDE.items():
        if in_home(section_id, family):
            continue
        text = replace_many(text, pairs)
    if not in_home(section_id, "模具"):
        text = text.replace("用通用模具顺手压出", "用部分应用直接得到")
    if sober:
        for pat, repl in WITTY_OPTION_NOTES:
            text = pat.sub(repl, text)
    return text


def walk(obj: Any, section_id: Optional[str] = None, key: Optional[str] = None) -> Any:
    if isinstance(obj, dict):
        local_sid = section_id
        if (
            isinstance(obj.get("id"), str)
            and "heading" in obj
            and ("content" in obj or "lead" in obj)
        ):
            local_sid = obj["id"]
        if isinstance(obj.get("sectionId"), str) and "options" in obj:
            local_sid = obj["sectionId"]
        out: Dict[str, Any] = {}
        for k, v in obj.items():
            if k in SKIP_KEYS:
                out[k] = v
                continue
            if k in SKIP_STRING_KEYS and isinstance(v, str):
                out[k] = v
                continue
            out[k] = walk(v, local_sid, k)
        return out
    if isinstance(obj, list):
        sober = key == "optionNotes"
        if sober:
            return [
                rewrite_text(x, section_id, True) if isinstance(x, str) else walk(x, section_id, key)
                for x in obj
            ]
        return [walk(x, section_id, key) for x in obj]
    if isinstance(obj, str):
        sober = key in {"explanation", "optionNotes"}
        return rewrite_text(obj, section_id, sober)
    return obj


def main() -> None:
    data = json.loads(CHAPTERS.read_text(encoding="utf-8"))
    new_data = [walk(ch) for ch in data]
    for ch in new_data:
        for sec in ch.get("sections") or []:
            if sec.get("id") == "type-parameters":
                sec["heading"] = "把类型做成「空白模具」：类型参数与别乱加约束"
            if sec.get("id") == "ch04-pattern-matching":
                sec["heading"] = "一（上）、按形状分拣：模式匹配拆数字、元组与列表"
    CHAPTERS.write_text(json.dumps(new_data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {CHAPTERS}")


if __name__ == "__main__":
    main()
