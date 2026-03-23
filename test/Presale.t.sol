// SPDX-License-Identifier: MIT

pragma solidity 0.8.24;

import "forge-std/Test.sol";
import "../src/Presale.sol";
import "../src/PresaleToken.sol";
import "forge-std/console.sol";

// Re-declare TokenPurchased event for use with vm.expectEmit in tests
event TokenPurchased(address indexed buyer, uint256 amountToken, uint256 ethAmount, string paymentMethod);

// ---------------------------------------------------------------------
// Mocks used only in tests (top-level declarations)
// ---------------------------------------------------------------------

contract MockAggregator is IAggregator {
    int256 public price;
    uint8 public decs;

    constructor(int256 _price, uint8 _decs) {
        price = _price;
        decs = _decs;
    }

    function latestRoundData()
        external
        view
        override
        returns (uint80, int256, uint256, uint256, uint80)
    {
        return (0, price, 0, 0, 0);
    }

    function decimals() external view override returns (uint8) {
        return decs;
    }

    function setPrice(int256 _p) external {
        price = _p;
    }
}


contract MockERC20 is ERC20 {
    uint8 private _decs;

    constructor(
        string memory name,
        string memory symbol,
        uint8 decs,
        uint256 initialSupply
    ) ERC20(name, symbol) {
        _decs = decs;
        // mint initialSupply as raw units to deployer (test contract)
        _mint(msg.sender, initialSupply);
    }

    function decimals() public view virtual override returns (uint8) {
        return _decs;
    }
}


// ---------------------------------------------------------------------
// Base test harness used by other test contracts
// ---------------------------------------------------------------------

contract PresaleTest is Test {
    Presale public presale;
    PresaleToken public saleToken;
    MockAggregator public aggregator;
    MockERC20 public stable;

    address public buyer = vm.addr(1);
    address public owner = vm.addr(2);
    uint256 public startingTime_ = block.timestamp;
    uint256 public endingTime_ = block.timestamp + 5000;
    uint256[][3] phases_;

    function setUp() public {
        // make a simple phase where price = 1 so math is easy to assert in tests
        phases_[0] = [10000, 1, block.timestamp + 1000];
        phases_[1] = [10000, 2, block.timestamp + 2000];
        phases_[2] = [10000, 3, block.timestamp + 3000];

        vm.startPrank(owner);

        // Deploy sale token (minted to this test contract)
        saleToken = new PresaleToken("Presale Token", "PST", 30000);

        // Deploy a mock price feed that returns 2000 with 8 decimals (i.e., 2000 * 1e8)
        aggregator = new MockAggregator(int256(2000 * 1e8), 8);

        // Deploy a mock stable coin (decs = 6) with some initial supply minted to this test contract
        stable = new MockERC20("Mock Stable", "MST", 0, 30000000);

        // Deploy presale; constructor sets accepted stable token
        presale = new Presale(
            phases_,
            address(aggregator),
            startingTime_,
            endingTime_,
            address(stable),
            address(saleToken)
        );

        // Approve presale to transfer sale tokens from owner (this contract)
        saleToken.approve(address(presale), type(uint256).max);

        // Transfer some stable coins to buyer for tests (transfer uses raw units)
        stable.transfer(buyer, 20000000);

        vm.stopPrank();
    }

    // Basic constructor checks
    function testConstructor() public {
        // Check initial state set by constructor
        assertEq(presale.phases(0, 0), phases_[0][0], "phase 0 supply should be set correctly");
        assertEq(presale.phases(0, 1), phases_[0][1], "phase 0 price should be set correctly");
        assertEq(presale.phases(0, 2), phases_[0][2], "phase 0 end time should be set correctly");

        assertEq(presale.phases(1, 0), phases_[1][0], "phase 1 supply should be set correctly");
        assertEq(presale.phases(1, 1), phases_[1][1], "phase 1 price should be set correctly");
        assertEq(presale.phases(1, 2), phases_[1][2], "phase 1 end time should be set correctly");

        assertEq(presale.phases(2, 0), phases_[2][0], "phase 2 supply should be set correctly");
        assertEq(presale.phases(2, 1), phases_[2][1], "phase 2 price should be set correctly");
        assertEq(presale.phases(2, 2), phases_[2][2], "phase 2 end time should be set correctly");

        assertEq(presale.startingTime(), startingTime_, "starting time should be set correctly");
        assertEq(presale.endingTime(), endingTime_, "ending time should be set correctly");
        assertEq(presale.aggregator(), address(aggregator), "aggregator address should be set correctly");
        assertEq(presale.saleTokenAddress(), address(saleToken), "sale token address should be set correctly");
        assertTrue(presale.acceptedPaymentTokens(address(stable)), "stable token should be accepted for payment");
        assertEq(presale.acceptedPaymentTokensList(0), address(stable), "accepted payment list should include the stable token");
    }

    // -------------------- buyTokensWithEther tests --------------------

    function testBuyWithEtherWithNoValueReverts() public {
        vm.prank(buyer);
        vm.expectRevert("Must send Ether");
        presale.buyTokensWithEther();
    }

    function testBuyWithEtherOutsidePresaleReverts() public {
        // advance time past endingTime
        vm.deal(buyer, 1 ether);
        vm.startPrank(buyer);

        vm.warp(endingTime_ + 1);
        vm.expectRevert("Presale is not active");
        presale.buyTokensWithEther{value: 1 ether}();

        vm.warp(startingTime_ - 1);
        vm.expectRevert("Presale is not active");
        presale.buyTokensWithEther{value: 1 ether}();

        vm.stopPrank();
    }

    function testBuyWithEther() public {
        uint256 expectedBalance = 2000;

        vm.warp(startingTime_ + 1); // ensure we are in the presale period
        // give buyer some ETH
        vm.deal(buyer, 5 ether);

        // Buyer purchases 1 ETH worth of tokens. With aggregator price = 2000 and decimals = 8,
        // computation in contract reduces to: ethAmount=1 -> tokenUnitAmount=2000 -> / phasePrice(1) = 2000 tokens
        vm.prank(buyer);
        presale.buyTokensWithEther{value: 1 ether}();

        uint256 balance = presale.userTokenBalance(buyer);
        uint256 totalTokensSold = presale.totalTokensSoldPerPhase(0);
        assertEq(balance, expectedBalance, "buyer should receive 2000 presale token units for 1 ETH");
        assertEq(totalTokensSold, expectedBalance, "total sold in phase 0 should be 2000 after purchase");
    }

    function testBuyWithEtherSurpasesPhaseLimitReverts() public {
        // ensure the first function's purchase is accounted for
        testBuyWithEther();

        // buy tokens up to the remaining limit of phase 1
        uint256 remainingSupply = phases_[0][0] - presale.totalTokensSoldPerPhase(0);
        uint256 amountToBuyInPhaseTokenUnits = remainingSupply * presale.phases(0, 1);
        (, int256 price, , , ) = MockAggregator(aggregator).latestRoundData();
        uint8 decimals = aggregator.decimals();

        uint256 amountToBuyInEther = (amountToBuyInPhaseTokenUnits * 10**decimals) / uint256(price);
        vm.deal(buyer, (amountToBuyInEther + 1) * 1 ether);

        vm.startPrank(buyer);
        presale.buyTokensWithEther{value: amountToBuyInEther * 1 ether}();

        vm.expectRevert("Current phase limit reached");
        presale.buyTokensWithEther{value: 1 ether}();
        vm.stopPrank();
    }

    function testBuyWithEtherSurpassesPhaseLimitOnPurchaseReverts() public {
        // ensure the first function's purchase is accounted for
        testBuyWithEther();

        // buy tokens up to the remaining limit of phase 1
        uint256 remainingSupply = phases_[0][0] - presale.totalTokensSoldPerPhase(0);
        uint256 amountToBuyInPhaseTokenUnits = remainingSupply * presale.phases(0, 1);
        (, int256 price, , , ) = MockAggregator(aggregator).latestRoundData();
        uint8 decimals = aggregator.decimals();

        uint256 amountToBuyInEther = (amountToBuyInPhaseTokenUnits * 10**decimals) / uint256(price);
        vm.deal(buyer, (amountToBuyInEther + 1) * 1 ether);

        vm.startPrank(buyer);
        vm.expectRevert("Current phase limit reached after purchase");
        presale.buyTokensWithEther{value: (amountToBuyInEther + 1) * 1 ether}();
        vm.stopPrank();
    }

    // -------------------- claim tests --------------------

    function testCanNotClaimWhenNotAllowed() public {
        vm.warp(endingTime_ - 1); // advance time past ending time to allow claiming
        vm.startPrank(buyer);
        vm.expectRevert("Presale is still active");
        presale.claimTokens();
        vm.stopPrank();
    }

    function testCanNotClaimWithZeroBalance() public {
        vm.warp(endingTime_ + 1); // advance time past ending time to allow claiming
        vm.startPrank(buyer);
        vm.expectRevert("No tokens to claim");
        presale.claimTokens();
        vm.stopPrank();
    }

    function testClaimTokensAfterEnd() public {
        testBuyWithEther(); // buyer has purchased tokens and has a balance to claim

        // advance time past endingTime
        vm.warp(endingTime_ + 1);

        // claim: presale will call transferFrom(owner(), buyer, amount)
        // owner is this test contract (deployment), and we approved presale to spend sale tokens in setUp
        uint256 balanceBefore = presale.userTokenBalance(buyer);
        vm.prank(buyer);
        presale.claimTokens();

        assertEq(presale.userTokenBalance(buyer), 0, "buyer token balance should be reset to 0 after claim");
        // buyer should have received the sale token raw amount equal to bought
        assertEq(saleToken.balanceOf(buyer), balanceBefore, "buyer should receive sale tokens equal to purchased units");
    }

    function testBuyWithUnacceptedTokenReverts() public {
        // deploy an unaccepted token
        MockERC20 other = new MockERC20("Other", "OTR", 6, 1_000_000);

        // transfer some to buyer and approve
        other.transfer(buyer, 1000);
        vm.prank(buyer);
        other.approve(address(presale), type(uint256).max);

        vm.prank(buyer);
        vm.expectRevert(bytes("Token not accepted"));
        presale.buyTokensWithOthers(address(other), 10);
    }
}


// ---------------------------------------------------------------------
// Tests for checkPresalePhase
// ---------------------------------------------------------------------

contract PresaleCheckPhaseTests is PresaleTest {
    function testCheckPresalePhaseRequiresActiveWindow() public {
        // before start
        vm.warp(startingTime_ - 1);
        vm.expectRevert("Presale is not active");
        presale.checkPresalePhase();

        // after end
        vm.warp(endingTime_ + 1);
        vm.expectRevert("Presale is not active");
        presale.checkPresalePhase();

        // inside window should succeed
        vm.warp(startingTime_ + 1);
        (uint256 idx, , ) = presale.checkPresalePhase();
        assertEq(idx, 0);
    }

    function testCheckPresalePhaseReturnsCorrectValuesPerPhase() public {
        // Phase 0
        vm.warp(startingTime_ + 1);
        (uint256 idx0, uint256 limit0, uint256 price0) = presale.checkPresalePhase();
        assertEq(idx0, 0);
        assertEq(limit0, phases_[0][0]);
        assertEq(price0, phases_[0][1]);

        // Phase 1 (after phase0 end but before phase1 end)
        vm.warp(phases_[0][2] + 1);
        (uint256 idx1, uint256 limit1, uint256 price1) = presale.checkPresalePhase();
        assertEq(idx1, 1);
        assertEq(limit1, phases_[1][0]);
        assertEq(price1, phases_[1][1]);

        // Phase 2 (after phase1 end but before phase2 end)
        vm.warp(phases_[1][2] + 1);
        (uint256 idx2, uint256 limit2, uint256 price2) = presale.checkPresalePhase();
        assertEq(idx2, 2);
        assertEq(limit2, phases_[2][0]);
        assertEq(price2, phases_[2][1]);
    }
}


// ---------------------------------------------------------------------
// Tests for price fetching and withdrawals
// ---------------------------------------------------------------------

contract PresaleWithdrawTests is PresaleTest {
    function testWithdrawEtherOnlyOwner() public {
        // fund presale by buying with ETH
        vm.warp(startingTime_ + 1);
        vm.deal(buyer, 2 ether);
        vm.prank(buyer);
        presale.buyTokensWithEther{value: 1 ether}();

        // ensure presale has balance
        assertEq(address(presale).balance, 1 ether);

        // owner withdraws
        uint256 contractBalance = address(presale).balance;
        uint256 ownerBefore = owner.balance;
        vm.prank(owner);
        presale.withdrawEther();
        assertEq(address(presale).balance, 0);
        assertEq(owner.balance, ownerBefore + contractBalance);
    }

    function testWithdrawEtherNonOwnerReverts() public {
        vm.prank(buyer);
        vm.expectRevert(); // onlyOwner
        presale.withdrawEther();
    }

    function testWithdrawOtherFundsOnlyOwner() public {
        // buyer pays with accepted stable token
        vm.warp(startingTime_ + 1);
        uint256 amountToBuy = 100;
        vm.startPrank(buyer);
        stable.approve(address(presale), type(uint256).max);
        presale.buyTokensWithOthers(address(stable), amountToBuy);
        vm.stopPrank();

        (uint256 idx, uint256 limit, uint256 price) = presale.checkPresalePhase();

        // presale should hold stable tokens
        uint256 balanceOfPresale = stable.balanceOf(address(presale));
        assertEq(balanceOfPresale, amountToBuy * price * uint256(stable.decimals()));

        // owner withdraws stable tokens
        uint256 ownerBefore = stable.balanceOf(owner);
        vm.prank(owner);
        presale.withdrawOtherFunds();

        // presale balance zero, owner received funds equal to expected transfer amount
        assertEq(stable.balanceOf(address(presale)), 0);
        assertEq(stable.balanceOf(owner), ownerBefore + balanceOfPresale);
    }

    function testWithdrawOtherFundsNonOwnerReverts() public {
        // non-owner tries to withdraw
        vm.prank(buyer);
        vm.expectRevert();
        presale.withdrawOtherFunds();
    }
}


// ---------------------------------------------------------------------
// Tests specifically for buyTokensWithOthers
// ---------------------------------------------------------------------

contract PresaleBuyOthersTests is PresaleTest {
    function testRequireAmountGreaterThanZero() public {
        // move into active window
        vm.warp(startingTime_ + 1);
        vm.prank(buyer);
        vm.expectRevert("Amount must be greater than zero");
        presale.buyTokensWithOthers(address(stable), 0);
    }

    function testRequirePresaleActiveWindow() public {
        // before start
        vm.warp(startingTime_ - 1);
        vm.prank(buyer);
        vm.expectRevert("Presale is not active");
        presale.buyTokensWithOthers(address(stable), 1);

        // after end
        vm.warp(endingTime_ + 1);
        vm.prank(buyer);
        vm.expectRevert("Presale is not active");
        presale.buyTokensWithOthers(address(stable), 1);
    }

    function testRequireTokenAccepted() public {
        // create an unaccepted token
        MockERC20 other = new MockERC20("Other", "OTR", 6, 1000 * (10 ** 6));
        vm.warp(startingTime_ + 1);
        vm.startPrank(buyer);
        vm.expectRevert("Token not accepted");
        presale.buyTokensWithOthers(address(other), 1);
        vm.stopPrank();
    }

    function testRequirePhaseLimitAfterPurchaseReverts() public {
        vm.warp(startingTime_ + 1);
        (uint256 phaseId, uint256 phaseLimit, uint256 phaseEndTime) = presale.checkPresalePhase();

        vm.startPrank(buyer);
        stable.approve(address(presale), type(uint256).max);

        presale.buyTokensWithOthers(address(stable), phaseLimit - 100);

        // attempt to buy amount > limit so second require (after increment) fails
        vm.expectRevert(bytes("Current phase limit reached after purchase"));
        presale.buyTokensWithOthers(address(stable), phaseLimit);
        vm.stopPrank();
    }

    function testSuccessfulPurchaseUpdatesBalancesAndEmitsEvent() public {
        vm.warp(startingTime_ + 1);
        vm.startPrank(buyer);
        stable.approve(address(presale), type(uint256).max);
        uint256 amountToBuy = 100;
        presale.buyTokensWithOthers(address(stable), amountToBuy);
        vm.stopPrank();

        // check balances and totals
        assertEq(presale.userTokenBalance(buyer), amountToBuy, "buyer token balance should reflect purchase amount in token units");
        (uint256 idx, , ) = presale.checkPresalePhase();
        uint256 totalSold = presale.totalTokensSoldPerPhase(idx);
        assertEq(totalSold, amountToBuy);
        assertEq(stable.balanceOf(address(presale)), amountToBuy * presale.phases(0, 1) * uint256(stable.decimals()));
    }
}


