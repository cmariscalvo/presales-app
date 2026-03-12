//SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/interfaces/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "./interfaces/IAggregator.sol";

contract Presale is Ownable {
    using SafeERC20 for IERC20;

    // Public variables
    uint256[][] public phases; // Array to hold phase information (e.g., phase limits, prices, etc.)
    mapping(uint256 => uint256) public totalTokensSoldPerPhase; // Mapping to track tokens sold per phase
    mapping(address => uint256) public userTokenBalance; // Mapping to track user token balances
    mapping(address => bool) public acceptedPaymentTokens; // List of accepted ERC20 tokens for payment
    address[] public acceptedPaymentTokensList; // List of accepted ERC20 tokens for payment
    address public saleTokenAddress; // SaleToken address

    // State variables
    uint256 public startingTime;
    uint256 public endingTime;
    address public aggregator; // Chainlink price feed aggregator address

    // Internal mappings
    mapping(bytes32 => bool) modulesEnabled;
    mapping(bytes32 => uint256) public modulePrices;

    event ModulePurchased(address indexed buyer, string moduleName, uint256 price);
    event TokenPurchased(address indexed buyer, uint256 amountToken, uint256 ethAmount, string paymentMethod);
    

    constructor(uint256[][] memory _phases, address _aggregator, uint256 _startingTime, uint256 _endingTime, address acceptedStableCoin, address _saleTokenAddress) Ownable(msg.sender) {
        phases = _phases;
        aggregator = _aggregator;
        startingTime = _startingTime;
        endingTime = _endingTime;
        acceptedPaymentTokens[acceptedStableCoin] = true;
        acceptedPaymentTokensList.push(acceptedStableCoin);
        saleTokenAddress = _saleTokenAddress;
    }
    /**
     * @notice Allows users to purchase tokens using Ether during the presale period.
     * @dev This function checks the presale phase, Ether price, and ensures the purchase respects the phase limits.
     *      It updates the user's token balance and the total tokens sold in the current phase.
     * @dev The Ether price is fetched and used to calculate the token amount based on the current phase price.
     */
    function buyTokensWithEther() public payable {
        // Logic to handle token purchase with Ether
        require(msg.value > 0, "Must send Ether");
        require(block.timestamp >= startingTime && block.timestamp <= endingTime, "Presale is not active");
        (uint256 currentPhase, uint256 phaseLimit, uint256 phasePrice,) = checkPresalePhase();
        require(totalTokensSoldPerPhase[currentPhase] < phaseLimit, "Current phase limit reached");

        (int256 currentTokenPrice, uint8 decimals) = getEtherPrice();
        uint256 ethAmount = msg.value / 1e18;
        uint256 tokenUnitAmount = ethAmount * uint256(currentTokenPrice) / 10 ** decimals;
        uint256 totalAmountToken = tokenUnitAmount / phasePrice;

        userTokenBalance[msg.sender] += totalAmountToken;
        totalTokensSoldPerPhase[currentPhase] += totalAmountToken;
        require(totalTokensSoldPerPhase[currentPhase] <= phaseLimit, "Current phase limit reached after purchase");
        emit TokenPurchased(msg.sender, totalAmountToken, msg.value, "ETH");
    }
    /**
     * @notice Allows users to purchase tokens using accepted ERC20 tokens during the presale period.
     * @dev Accepted tokens are defined in the `acceptedPaymentTokens` mapping. Users must approve the presale contract to spend their tokens before calling this function.
     * @param _tokenAddress The address of the ERC20 token used for payment.
     * @param _amount The amount of presale tokens the user wants to buy.
     */
    function buyTokensWithOthers(address _tokenAddress, uint256 _amount ) public {
        require(_amount > 0, "Amount must be greater than zero");
        require(block.timestamp >= startingTime && block.timestamp <= endingTime, "Presale is not active");
        require(acceptedPaymentTokens[_tokenAddress], "Token not accepted");
        (uint256 currentPhase, uint256 phaseLimit, uint256 phasePrice,) = checkPresalePhase();
        require(totalTokensSoldPerPhase[currentPhase] <= phaseLimit, "Current phase limit reached");

        uint256 totalPrice = _amount * phasePrice;
        uint256 totalPriceInStableCoin = totalPrice * ERC20(_tokenAddress).decimals(); // Adjusting for token decimals
        userTokenBalance[msg.sender] += _amount;
        totalTokensSoldPerPhase[currentPhase] += _amount;
        require(totalTokensSoldPerPhase[currentPhase] <= phaseLimit, "Current phase limit reached after purchase");

        IERC20(_tokenAddress).safeTransferFrom(msg.sender, address(this), totalPriceInStableCoin);

        emit TokenPurchased(msg.sender, _amount, totalPriceInStableCoin, ERC20(_tokenAddress).symbol());
    }
    /**
     * @notice Allows users to claim their purchased tokens after the presale has ended.
     * @dev Users can only claim tokens if the presale period has ended and they have a positive token balance.
     *      The function resets the user's token balance before transferring the tokens to prevent reentrancy issues
     */
    function claimTokens() public {
            require(block.timestamp > endingTime, "Presale is still active");
            uint256 amountToClaim = userTokenBalance[msg.sender];
            require(amountToClaim > 0, "No tokens to claim");
            userTokenBalance[msg.sender] = 0; // Reset the user's token balance before transfer
            IERC20(saleTokenAddress).safeTransferFrom(owner(), msg.sender, amountToClaim); // requires the owner to have approved the presale contract to transfer tokens on their behalf
    }
    /**
     * @notice Checks the current presale phase and returns relevant details.
     * @dev This function is used to determine the current phase of the presale.
     */
    function checkPresalePhase() public view returns(uint256, uint256, uint256, uint256) {
        require(block.timestamp >= startingTime && block.timestamp <= endingTime, "Presale is not active");
        for (uint256 i = 0; i < phases.length; i++){
            if (block.timestamp < phases[i][3]) {
                return (i, phases[i][0], phases[i][1], phases[i][2]);
            }
        }
    }
    /**
     * @notice Gets the current price of Ether from chainlink feed.
     * @dev This function interacts with a price feed aggregator to retrieve the latest Ether price.
     */
    function getEtherPrice() internal view returns (int256, uint8) {
        (, int256 price, , , ) = IAggregator(aggregator).latestRoundData();
        uint8 numberOfDecimals = IAggregator(aggregator).decimals();
        return (price, numberOfDecimals);
    }
    /**
     * @notice Allows the owner to withdraw Ether from the contract.
     */
    function withdrawEther() public onlyOwner {
        (bool success, ) = msg.sender.call{value: address(this).balance}("");
        require(success, "Transfer failed");
    }
    /**
     * @notice Allows the owner to withdraw any ERC20 tokens from the contract.
     */
    function withdrawOtherFunds() public onlyOwner {
        for (uint256 i; i < acceptedPaymentTokensList.length; i++) {
            address tokenAddress = acceptedPaymentTokensList[i];
            uint256 balance = IERC20(tokenAddress).balanceOf(address(this));
            if (balance > 0) {
                IERC20(tokenAddress).safeTransfer(msg.sender, balance);
            }
        }
    }
}